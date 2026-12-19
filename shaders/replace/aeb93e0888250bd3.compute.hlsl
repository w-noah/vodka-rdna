// aeb93e0888250bd3, compute: Primary_GatherVBuffer.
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
// aeb93e0888250bd3.compute.views (view 0 at t248 space1, table at root parameter 1 dword 32; view 1 at t249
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
// - Sites 1 and 2: the count past 0xfffe, a constant of the code, ends the walk (0xb64-0xb6c, 0x1bbc-0x1bc4) with
//   the cap flag (v43, v50; site1_cap, site2_cap) all ones. The code after X takes the flag as a hit and gives the
//   ray the nearest back face's result (0x14cc-0x1530, 0x252c-0x2588).
// - Site 3: the count reaching 0xffffffff, a constant of the code, ends the walk (0x422c-0x4234) with the cap flag
//   v45 (site3_cap) all ones, which the code after X takes as a hit (0x47f8-0x481c).
//
// The reading of the sites:
//
// # Query sites: aeb93e0888250bd3 (Primary_GatherVBuffer) [V unless marked]
// Offsets are the console program's. Branch targets are offset + 4 + 4 · simm16. Wave32, 64-bit form,
// three node tests, three sites. 3592426e3e9142d8's sites 5, 6 and 7 without the far structure,
// laid out as a74a0746279f960d is; so no pair. Each item below was
// read at this program's addresses. A wave is one probe, a lane one ray along one of its directions [I].
//
// ## Views
// - Table at s5, +0x80: the near structure, `s_load_dwordx4 s[56:59]` at 0x70; sites 1 and 2.
// - Table at s5, +0xc0: the third structure, `s_load_dwordx4 s[0:3]` at 0x3fb0; site 3.
//
// ## The sites
//
// | Site 1 | |
// |---|---|
// | E, X | 0x9a8, 0x1488 |
// | Node test | 0xc10 |
// | Ray | t max v10; origin v29, v31, v34; direction v28, v30, v32 |
// | View, root | view load 0x70; root 0x8bc |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0x58 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 18 Hit, 14 Instance, 10 CommittedTOrEntry, 22 HitKind, 21 BaryI, 20 BaryJ, 43 Zero |
// | Field loads after X | 0x1534 Contribution, 0x1560 Base, 0x1590 Geometry, 0x15d8 Base, 0x1608 Geometry, 0x1650 InstanceIndex, 0x1680 Base, 0x16c8 Primitive |
// | Body | C 0xfdc, J 0x1314, decision v59, Commit::Eq(u32::MAX); candidates 41 T, 52 HitKind, 12 Hit, 26 Instance; loads 0x1014 Contribution, 0x1040 Base, 0x1070 Geometry, 0x1174 InstanceId, 0x11f8 Base, 0x1240 Primitive, 0x12ac InstanceId |
//
// - Entered from 0x964; the head 0x9a0 (puts EXEC back) only by the back edge from 0x1484 (the block 0x99c is
//   reached by nothing). X 0x1488 puts back the EXEC saved before the walk.
// - Mask: instance +48 against 0x58000000 (0xd54). Cull multiplier 0 (0xec8): no culling. Opacity bits the constant 2
//   (0xecc): force non-opaque. t test 0 <= t < t max (0xf5c and the compare after it).
// - Committed: triangle v18, instance v14 (0 before the walk), t v10, hit kind v22, I v21, J v20; v43 all ones on
//   the iteration cap.
// - Body: the material record at the candidate's contribution plus geometry index decides by its flag bits and the
//   face; it keeps the nearest t of some rejected classes for the code after X.
//
// | Site 2 | |
// |---|---|
// | E, X | 0x1a00, 0x24e0 |
// | Node test | 0x1c68 |
// | Ray | t max v10; origin v36, v38, v45; direction v34, v37, v39 |
// | View, root | view load 0x70; root 0x1948 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0x58 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 23 Hit, 14 Instance, 10 CommittedTOrEntry, 22 HitKind, 21 BaryI, 20 BaryJ, 50 Zero |
// | Field loads after X | 0x258c Contribution, 0x25b8 Base, 0x25e8 Geometry, 0x2630 Base, 0x2660 Geometry, 0x26a8 InstanceIndex, 0x26d8 Base, 0x2720 Primitive |
// | Body | C 0x2034, J 0x236c, decision v66, Commit::Eq(u32::MAX); candidates 48 T, 59 HitKind, 25 Hit, 33 Instance; loads 0x206c Contribution, 0x2098 Base, 0x20c8 Geometry, 0x21cc InstanceId, 0x224c Base, 0x2298 Primitive, 0x2304 InstanceId |
//
// - Entered from 0x19f0; the head 0x19f8 only by the back edge from 0x24dc (0x19f4 reached by nothing); X 0x24e0.
//   On the lanes the first phase left with no hit and no back face, from a moved origin.
// - Mask 0x58 (0x1dac); cull multiplier 0 (0x1f20); force non-opaque (0x1f24); t min 0 (0x1fb4).
// - Committed: triangle v23, instance v14, t v10, hit kind v22, I v21, J v20 (entering with what site 1 left); cap
//   flag v50.
//
// | Site 3 | |
// |---|---|
// | E, X | 0x4070, 0x47f0 |
// | Node test | 0x42d8 |
// | Ray | t max v21; origin v30, v32, v39; direction v29, v31, v34 |
// | View, root | view load 0x3fb0; root 0x4030 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0xff |
// | t min | Tmin::Const(0.0) |
// | Outputs | 26 Hit, 21 CommittedTOrEntry, 45 Zero |
// | Field loads after X | none |
// | Body | C 0x468c, J 0x46a0, decision v46, Commit::Ne(0xfe); candidates 42 T, 46 HitKind, 48 Zero, 25 Hit; loads  |
//
// - Entered from 0x4064; the head 0x4068 only by the back edge from 0x47ec; X 0x47f0.
// - Mask: any bit of +48's top byte (0x441c): 0xff. Cull multiplier 0 (0x4584); force non-opaque (0x4588); t min 0
//   (0x461c).
// - Body 0x468c-0x46a0: keeps the nearest front face's t in v22, commits where the kind v46 is not 0xfe (a back
//   face), XORing the instance's counter-clockwise bit v48 in itself.
// - Committed: triangle v26, t v21, cap flag v45.
//
// ## After X
// - Sites 1 and 2: the committed instance's +52, +60 (three times), +112 and the triangle's +48 (twice) and +52 or
//   +56, with the hit kind and barycentrics [I: the hit's material and point for the gather].
// - Site 3: whether a triangle was committed, its t and the front-face t the body kept.

static uint _564;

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
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1085;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1696;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _4389;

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
    uint _89 = (_84 & 4294967264u) + WaveGetLaneIndex();
    uint4 _98 = asuint(_59_m0[1u]);
    uint _99 = _98.y;
    uint _100 = _98.x;
    uint _107 = min((((_100 + 416u) >> 5u) << 2u), 2147483584u);
    uint _113 = min((((_100 + 640u) >> 5u) << 2u), 2147483584u);
    uint _119 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
    uint _120 = min(_119, 999999u);
    uint _132 = asuint(asfloat(view_shifts.Load<uint>((min((min(_119, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
    uint _149 = min((((_100 + 1152u) >> 5u) << 2u), 2147483584u);
    uint _150 = _79.y;
    uint _157 = 1032u + _132;
    uint _167 = asuint(asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_157 < _132) ? 1032u : _157), 2147483584u) >> 2u) * 4 + 0)));
    uint _168 = 1036u + _132;
    uint _177 = asuint(asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_168 < _132) ? 1036u : _168), 2147483584u) >> 2u) * 4 + 0)));
    uint _178 = 1416u + _132;
    uint _187 = asuint(asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_178 < _132) ? 1416u : _178), 2147483584u) >> 2u) * 4 + 0)));
    uint _191 = min((((_99 + 512u) >> 5u) << 2u), 2147483584u);
    uint _196 = asuint(asfloat(table_lists.Load<uint>((_191 >> 2u) * 4 + 0)));
    bool _199 = (_196 >> 31u) != 0u;
    uint _204 = min((_199 ? 606783u : _196), 999999u);
    uint _209 = min(((_199 ? (_196 << 4u) : 0u) + 192u), 2147483584u) >> 2u;
    float3 _220 = asfloat(uint3(heap_ByteAddressBuffer(_204).Load<uint>(_209 * 4 + 0), heap_ByteAddressBuffer(_204).Load<uint>((_209 + 1u) * 4 + 0), heap_ByteAddressBuffer(_204).Load<uint>((_209 + 2u) * 4 + 0)));
    float _223 = _220.z;
    uint _224 = _177 * _167;
    uint _227 = (_187 * _187) >> 5u;
    float _231 = 1.0f / float(_224);
    float _234 = 1.0f / float(_167);
    float _235 = 1.0f / float(_227);
    float _236 = 1.0f / float(_177);
    float _237 = 4294966784.0f * _231;
    float _242 = 4294966784.0f * _234;
    bool _243 = _234 == 0.0f;
    float _245 = 4294966784.0f * _235;
    float _249 = 4294966784.0f * _236;
    bool _250 = _236 == 0.0f;
    uint _253 = WaveReadLaneFirst(uint((_231 == 0.0f) ? 0.0f : _237));
    uint _256 = WaveReadLaneFirst(uint((_235 == 0.0f) ? 0.0f : _245));
    uint _257 = WaveReadLaneFirst(uint(_243 ? 0.0f : _242));
    uint _258 = WaveReadLaneFirst(uint(_250 ? 0.0f : _249));
    uint _272 = uint((uint64_t(_81) * uint64_t(_256 + uint((uint64_t(_256) * uint64_t((-_227) * _256)) >> 32ull))) >> 32ull);
    uint _274 = _81 - (_272 * _227);
    bool _276 = _227 <= _274;
    uint _277 = _276 ? (_272 + 1u) : _272;
    uint _279 = _276 ? (_274 - _227) : _274;
    bool _281 = _227 <= _279;
    float4 _285 = heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min(((_99 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min((_281 ? (_277 + 1u) : _277), 134217727u));
    uint _291 = _281 ? (_279 - _227) : _279;
    uint _292 = _187 >> 3u;
    float _295 = 1.0f / float(_292);
    float _296 = 4294966784.0f * _295;
    uint _300 = WaveReadLaneFirst(uint((_295 == 0.0f) ? 0.0f : _296));
    uint _312 = uint((uint64_t(_291) * uint64_t(_300 + uint((uint64_t(_300) * uint64_t((-_292) * _300)) >> 32ull))) >> 32ull);
    uint _314 = _291 - (_312 * _292);
    bool _316 = _292 <= _314;
    uint _317 = _316 ? (_314 - _292) : _314;
    bool _319 = _292 <= _317;
    uint _323 = ((_319 ? (_317 - _292) : _317) << 3u) + (_89 % 8u);
    uint _324 = _316 ? (_312 + 1u) : _312;
    uint _329 = ((_319 ? (_324 + 1u) : _324) << 2u) + ((_89 / 8u) % 4u);
    uint _337 = WaveReadLaneFirst(asuint(_285.x));
    uint _338 = WaveReadLaneFirst(asuint(_285.y));
    uint _339 = _337 & 268435455u;
    uint _341 = _337 >> 29u;
    uint64_t _343 = uint64_t(_339);
    uint _347 = uint((_343 * uint64_t(_253 + uint((uint64_t(_253) * uint64_t((-_224) * _253)) >> 32ull))) >> 32ull);
    uint _350 = _339 - (_347 * _224);
    bool _351 = _224 <= _350;
    uint _352 = _351 ? (_347 + 1u) : _347;
    uint _357 = (_224 <= (_351 ? (_350 - _224) : _350)) ? (_352 + 1u) : _352;
    float _367 = 0.5f + float(_357);
    uint _372 = uint((_343 * uint64_t(_258 + uint((uint64_t(_258) * uint64_t((-_177) * _258)) >> 32ull))) >> 32ull);
    uint _374 = _339 - (_372 * _177);
    bool _376 = _177 <= _374;
    float _377 = _367 * _234;
    uint _381 = _376 ? (_372 + 1u) : _372;
    uint _383 = _376 ? (_374 - _177) : _374;
    bool _385 = _177 <= _383;
    uint _389 = _385 ? (_381 + 1u) : _381;
    uint _404 = _389 - (uint((uint64_t(_389) * uint64_t(_257 + uint((uint64_t(_257) * uint64_t((-_167) * _257)) >> 32ull))) >> 32ull) * _167);
    uint _407 = (_167 <= _404) ? (_404 - _167) : _404;
    uint _410 = (_167 <= _407) ? (_407 - _167) : _407;
    uint _413 = _385 ? (_383 - _177) : _383;
    uint _414 = _341 << 4u;
    uint _416 = _414 + 1040u;
    float _418 = 0.5f + float(_410);
    uint _419 = _416 + _132;
    uint _427 = _416 + 4u;
    uint _428 = _427 + _132;
    uint _436 = _416 + 8u;
    uint _437 = _436 + _132;
    uint _445 = _416 + 12u;
    uint _447 = _445 + _132;
    float _454 = asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_447 < _132) ? _445 : _447), 2147483584u) >> 2u) * 4 + 0));
    uint _455 = _414 + 1132u;
    float _457 = 0.5f + float(_413);
    uint _458 = _455 + _132;
    float _466 = _418 * _234;
    float _470 = _457 * _236;
    float _476 = mad(_454, mad(((_367 == 0.0f) || _243) ? 0.0f : _377, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_419 < _132) ? _416 : _419), 2147483584u) >> 2u) * 4 + 0)));
    uint _477 = asuint(_476);
    float _478 = mad(_454, mad(((_418 == 0.0f) || _243) ? 0.0f : _466, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_428 < _132) ? _427 : _428), 2147483584u) >> 2u) * 4 + 0)));
    uint _479 = asuint(_478);
    float _481 = mad(asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_458 < _132) ? _455 : _458), 2147483584u) >> 2u) * 4 + 0)), mad(((_457 == 0.0f) || _250) ? 0.0f : _470, 2.0f, -1.0f), asfloat(heap_ByteAddressBuffer(_120).Load<uint>((min(((_437 < _132) ? _436 : _437), 2147483584u) >> 2u) * 4 + 0)));
    uint _482 = asuint(_481);
    float _483 = (-0.25f) + _476;
    float _485 = (-0.25f) + _478;
    float _486 = (-0.25f) + _481;
    float _487 = _483 - _220.x;
    float _488 = _485 - _220.y;
    float _490 = _486 - _223;
    uint _503 = (((((_187 * _323) + _329) << 8u) >> 8u) * 12616645u) + 1013904223u;
    uint _510 = min((((_99 + 256u) >> 5u) << 2u), 2147483584u);
    uint _517 = 1013904223u + ((WaveReadLaneFirst(asuint(floor(_488))) & 16777215u) * 12616645u);
    uint _524 = (((_517 << 8u) >> 8u) * ((_503 << 8u) >> 8u)) + (1013904223u + ((WaveReadLaneFirst(asuint(floor(_487))) & 16777215u) * 12616645u));
    uint _530 = min((((_99 + 480u) >> 5u) << 2u), 2147483584u);
    uint _531 = 1013904223u + ((WaveReadLaneFirst(asuint(floor(_490))) & 16777215u) * 12616645u);
    uint _533 = (_524 << 8u) >> 8u;
    uint _537 = (_533 * ((_531 << 8u) >> 8u)) + _517;
    uint _540 = (_537 << 8u) >> 8u;
    uint _542 = (_533 * _540) + _531;
    uint _549 = min((((_99 + 544u) >> 5u) << 2u), 2147483584u);
    uint _554 = asuint(asfloat(table_lists.Load<uint>((_549 >> 2u) * 4 + 0)));
    bool _556 = (_554 >> 31u) != 0u;
    uint _559 = _556 ? (_554 << 4u) : 0u;
    uint _560 = min((_556 ? 606783u : _554), 999999u);
    float3 _569 = asfloat(uint3(_564, _564, heap_ByteAddressBuffer(_560).Load<uint>(((min(_559, 2147483584u) >> 2u) + 2u) * 4 + 0)));
    float _570 = _569.z;
    uint _574 = (_540 * ((_542 << 8u) >> 8u)) + _503;
    uint _576 = (_537 >> 12u) ^ _537;
    float _581 = 0.5f + float(_329);
    uint _587 = (((_576 << 8u) >> 8u) * ((((_574 >> 12u) ^ _574) << 8u) >> 8u)) + ((_524 >> 12u) ^ _524);
    float _599 = 1.0f / float(_187);
    float _600 = 0.5f + float(_323);
    float _606 = mad(_570, mad(5.9604644775390625e-08f, float(16777215u & _587), -0.5f), _600);
    float _607 = mad(_570, mad(5.9604644775390625e-08f, float(16777215u & ((((_587 << 8u) >> 8u) * ((((_542 >> 12u) ^ _542) << 8u) >> 8u)) + _576)), -0.5f), _581);
    float _608 = _606 * _599;
    bool _610 = _599 == 0.0f;
    float _613 = _607 * _599;
    float _617 = mad(((_606 == 0.0f) || _610) ? 0.0f : _608, 2.0f, -1.0f);
    float _619 = mad(((_607 == 0.0f) || _610) ? 0.0f : _613, 2.0f, -1.0f);
    float _622 = 1.0f - abs(_617);
    uint _623 = 2147483647u & asuint(_617);
    float _627 = _622 - abs(_619);
    float _629 = 1.0f - abs(_627);
    bool _632 = (0.0f < _629) || (0.0f > _629);
    float _633 = 1.0f / _629;
    float _638 = asfloat(2147483647u & asuint(_619)) - asfloat(_623);
    float _646 = asfloat(_632 ? asuint(mad(asfloat(_632 ? asuint(_638) : _623), asfloat(_632 ? asuint(_633) : 0u), 1.0f)) : 0u);
    float _647 = 0.785398185253143310546875f * _646;
    float _653 = asfloat(_632 ? asuint((_646 == 0.0f) ? 0.0f : _647) : 0u);
    float _654 = 0.15915493667125701904296875f * _653;
    float _660 = (-0.0f) - _629;
    uint _663 = (_341 + 20u) << 4u;
    float _670 = asfloat(heap_ByteAddressBuffer(_560).Load<uint>((min((_559 + 64u), 2147483584u) >> 2u) * 4 + 0));
    uint _671 = asuint(_670);
    float _700 = sqrt(mad(_660, _629, 2.0f));
    float _702 = (-0.0f) - trunc((_653 == 0.0f) ? 0.0f : _654);
    float _703 = mad(_653, 0.15915493667125701904296875f, _702);
    float _704 = mad(_660, _629, 1.0f);
    float _707 = _703 - round(_703);
    float _709 = (_703 == 0.0f) ? _703 : _707;
    float _710 = _709 * 6.283185482025146484375f;
    float _713 = abs(_709);
    float _716 = (_713 == 0.25f) ? 0.0f : cos(_710);
    float _721 = (_713 == 0.5f) ? 0.0f : sin(_710);
    float _725 = (-0.0f) - abs(_704);
    float _726 = (0.0f > _627) ? _725 : asfloat(2147483647u & asuint(_704));
    uint _727 = asuint(_726);
    float _729 = _700 * _629;
    float _733 = ((_700 == 0.0f) || (_629 == 0.0f)) ? 0.0f : _729;
    uint _736 = 1101004800u | _671;
    uint _742 = asuint(((_736 & 2147483647u) == 0u) ? asfloat(_736) : min(20.0f, _670));
    uint _744 = asuint(asfloat(heap_ByteAddressBuffer(_560).Load<uint>((min((_559 + (_663 & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _357;
    uint _745 = asuint(asfloat(heap_ByteAddressBuffer(_560).Load<uint>((min((_559 + ((_663 + 4u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _410;
    uint _746 = asuint(asfloat(heap_ByteAddressBuffer(_560).Load<uint>((min((_559 + ((_663 + 8u) & 4294967292u)), 2147483584u) >> 2u) * 4 + 0))) + _413;
    float _750 = (-0.0f) - abs(_716);
    float _751 = (0.0f > _617) ? _750 : asfloat(2147483647u & asuint(_716));
    float _755 = _751 * _733;
    bool _757 = _733 == 0.0f;
    float _759 = ((_751 == 0.0f) || _757) ? 0.0f : _755;
    uint _760 = asuint(_759);
    float _764 = (-0.0f) - abs(_721);
    float _765 = (0.0f > _619) ? _764 : asfloat(2147483647u & asuint(_721));
    float _766 = _765 * _733;
    float _769 = ((_765 == 0.0f) || _757) ? 0.0f : _766;
    uint _770 = asuint(_769);
    uint _801;
    if (int((_744 | _745) | _746) < int(0u))
    {
        _801 = 0u;
    }
    else
    {
        uint _6710;
        if ((_167 <= _744) || ((_167 <= _745) || (_177 <= _746)))
        {
            _6710 = 0u;
        }
        else
        {
            uint _6709;
            if (_341 == 0u)
            {
                _6709 = 4294967295u;
            }
            else
            {
                uint _779 = _167 >> 2u;
                uint _780 = _177 >> 2u;
                uint _797;
                if ((_779 >= _744) || ((_779 >= _745) || (_780 >= _746)))
                {
                    _797 = 0u;
                }
                else
                {
                    uint _788 = (_779 * 3u) + 4294967295u;
                    _797 = ((_788 > _744) && ((_788 > _745) && (((_780 * 3u) + 4294967295u) > _746))) ? 4294967295u : 0u;
                }
                _6709 = (!(4294967295u == _797)) ? 4294967295u : 0u;
            }
            _6710 = _6709;
        }
        _801 = _6710;
    }
    uint _896;
    if (4294967295u == _801)
    {
        uint _811 = asuint(asfloat(table_lists.Load<uint>((_549 >> 2u) * 4 + 0)));
        bool _813 = (_811 >> 31u) != 0u;
        uint _817 = min((_813 ? 606783u : _811), 999999u);
        uint _851 = WaveReadLaneFirst(asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_100 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(((((_177 * _745) + _746) + ((_177 * _744) * _167)) + (asuint(asfloat(heap_ByteAddressBuffer(_817).Load<uint>((min(((_813 ? (_811 << 4u) : 0u) + 16u), 2147483584u) >> 2u) * 4 + 0))) * _341)), 134217727u)).x));
        uint _6708;
        if ((_851 & 536870912u) != 0u)
        {
            _6708 = _742;
        }
        else
        {
            uint _870 = _187 + 2u;
            float4 _880 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_100 + 2848u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2((_323 + (_870 * (_851 & 127u))) + 1u, (_329 + (_870 * ((_851 >> 7u) & 1023u))) + 1u), 0u));
            float _883 = _880.x;
            float _884 = 1.10000002384185791015625f * _883;
            float _887 = (_883 == 0.0f) ? 0.0f : _884;
            uint _890 = _671 | asuint(_887);
            _6708 = asuint(((_890 & 2147483647u) == 0u) ? asfloat(_890) : min(_670, _887));
        }
        _896 = _6708;
    }
    else
    {
        _896 = _742;
    }
    uint _899 = (_477 >> 23u) & 255u;
    bool _905 = _899 == 255u;
    bool _906 = (_477 & 8388607u) == 0u;
    uint _913 = _905 ? 9u : ((_899 == 0u) ? (_906 ? 6u : 7u) : 8u);
    uint _922 = ((!_906) && _905) ? uint((_477 & 4194304u) != 0u) : (((_477 >> 31u) != 0u) ? (11u - _913) : _913);
    uint _927 = (_479 >> 23u) & 255u;
    bool _931 = _927 == 255u;
    bool _932 = (_479 & 8388607u) == 0u;
    uint _937 = _931 ? 9u : ((_927 == 0u) ? (_932 ? 6u : 7u) : 8u);
    uint _944 = ((!_932) && _931) ? uint((_479 & 4194304u) != 0u) : (((_479 >> 31u) != 0u) ? (11u - _937) : _937);
    uint _951 = (_482 >> 23u) & 255u;
    bool _955 = _951 == 255u;
    bool _956 = (_482 & 8388607u) == 0u;
    uint _961 = _955 ? 9u : ((_951 == 0u) ? (_956 ? 6u : 7u) : 8u);
    uint _968 = ((!_956) && _955) ? uint((_482 & 4194304u) != 0u) : (((_482 >> 31u) != 0u) ? (11u - _961) : _961);
    uint _972 = (0.0f <= asfloat(_896)) ? _896 : 1176256512u;
    bool _6304;
    uint _6578;
    uint _6584;
    uint _6590;
    uint _6596;
    uint _6602;
    uint _6608;
    uint _6614;
    uint _6620;
    uint _6626;
    uint _6632;
    uint _6638;
    uint _6644;
    uint _6650;
    uint _6656;
    uint _6662;
    uint _6668;
    uint _6674;
    uint _6680;
    bool _6716;
    if ((((3u >> _922) & 1u) != 0u) || ((((3u >> _944) & 1u) != 0u) || (((3u >> _968) & 1u) != 0u)))
    {
        _6578 = _564;
        _6584 = _564;
        _6590 = _564;
        _6596 = _564;
        _6602 = _564;
        _6608 = _564;
        _6614 = _564;
        _6620 = _564;
        _6626 = _564;
        _6632 = _564;
        _6638 = _564;
        _6644 = _564;
        _6650 = _564;
        _6656 = _564;
        _6662 = _564;
        _6668 = _564;
        _6674 = _564;
        _6680 = _564;
        _6716 = false;
        _6304 = true;
    }
    else
    {
        uint _6577;
        uint _6583;
        uint _6589;
        uint _6595;
        uint _6601;
        uint _6607;
        uint _6613;
        uint _6619;
        uint _6625;
        uint _6631;
        uint _6637;
        uint _6643;
        uint _6649;
        uint _6655;
        uint _6661;
        uint _6667;
        uint _6673;
        uint _6679;
        bool _6715;
        bool _6717;
        if ((((516u >> _922) & 1u) != 0u) || ((((516u >> _944) & 1u) != 0u) || (((516u >> _968) & 1u) != 0u)))
        {
            _6577 = _564;
            _6583 = _564;
            _6589 = _564;
            _6595 = _564;
            _6601 = _564;
            _6607 = _564;
            _6613 = _564;
            _6619 = _564;
            _6625 = _564;
            _6631 = _564;
            _6637 = _564;
            _6643 = _564;
            _6649 = _564;
            _6655 = _564;
            _6661 = _564;
            _6667 = _564;
            _6673 = _564;
            _6679 = _564;
            _6715 = false;
            _6717 = true;
        }
        else
        {
            uint _989 = (_770 >> 23u) & 255u;
            bool _993 = _989 == 255u;
            bool _994 = (_770 & 8388607u) == 0u;
            uint _999 = _993 ? 9u : ((_989 == 0u) ? (_994 ? 6u : 7u) : 8u);
            uint _1006 = ((!_994) && _993) ? uint((_770 & 4194304u) != 0u) : (((_770 >> 31u) != 0u) ? (11u - _999) : _999);
            uint _1011 = (_760 >> 23u) & 255u;
            bool _1015 = _1011 == 255u;
            bool _1016 = (_760 & 8388607u) == 0u;
            uint _1021 = _1015 ? 9u : ((_1011 == 0u) ? (_1016 ? 6u : 7u) : 8u);
            uint _1028 = ((!_1016) && _1015) ? uint((_760 & 4194304u) != 0u) : (((_760 >> 31u) != 0u) ? (11u - _1021) : _1021);
            uint _1033 = (_727 >> 23u) & 255u;
            bool _1037 = _1033 == 255u;
            bool _1038 = (_727 & 8388607u) == 0u;
            uint _1043 = _1037 ? 9u : ((_1033 == 0u) ? (_1038 ? 6u : 7u) : 8u);
            uint _1050 = ((!_1038) && _1037) ? uint((_727 & 4194304u) != 0u) : (((_727 >> 31u) != 0u) ? (11u - _1043) : _1043);
            uint _6576;
            uint _6582;
            uint _6588;
            uint _6594;
            uint _6600;
            uint _6606;
            uint _6612;
            uint _6618;
            uint _6624;
            uint _6630;
            uint _6636;
            uint _6642;
            uint _6648;
            uint _6654;
            uint _6660;
            uint _6666;
            uint _6672;
            uint _6678;
            bool _6714;
            if ((((3u >> _1006) & 1u) != 0u) || ((((3u >> _1028) & 1u) != 0u) || (((3u >> _1050) & 1u) != 0u)))
            {
                _6576 = 3212836864u;
                _6582 = 31u;
                _6588 = 0u;
                _6594 = 0u;
                _6600 = 4294967295u;
                _6606 = 4294967295u;
                _6612 = 4294967295u;
                _6618 = 0u;
                _6624 = 0u;
                _6630 = 0u;
                _6636 = 0u;
                _6642 = 0u;
                _6648 = 0u;
                _6654 = 0u;
                _6660 = 4294967295u;
                _6666 = 4294967295u;
                _6672 = 0u;
                _6678 = 0u;
                _6714 = true;
            }
            else
            {
                uint _6575;
                uint _6581;
                uint _6587;
                uint _6593;
                uint _6599;
                uint _6605;
                uint _6611;
                uint _6617;
                uint _6623;
                uint _6629;
                uint _6635;
                uint _6641;
                uint _6647;
                uint _6653;
                uint _6659;
                uint _6665;
                uint _6671;
                uint _6677;
                bool _6713;
                if ((((516u >> _1006) & 1u) != 0u) || ((((516u >> _1028) & 1u) != 0u) || (((516u >> _1050) & 1u) != 0u)))
                {
                    _6575 = 3212836864u;
                    _6581 = 31u;
                    _6587 = 0u;
                    _6593 = 0u;
                    _6599 = 4294967295u;
                    _6605 = 4294967295u;
                    _6611 = 4294967295u;
                    _6617 = 0u;
                    _6623 = 0u;
                    _6629 = 0u;
                    _6635 = 0u;
                    _6641 = 0u;
                    _6647 = 0u;
                    _6653 = 0u;
                    _6659 = 4294967295u;
                    _6665 = 4294967295u;
                    _6671 = 0u;
                    _6677 = 0u;
                    _6713 = true;
                }
                else
                {
                    uint _1078 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u;
                    _66[_1078 >> 2u] = 4294967295u;
                    float _1082 = asfloat(_972);
                    bool _1116 = ((((((0.0f <= _1082) && (!(isnan(_476) || isnan(_476)))) && (!(isnan(_478) || isnan(_478)))) && (!(isnan(_481) || isnan(_481)))) && (!(isnan(_759) || isnan(_759)))) && (!(isnan(_769) || isnan(_769)))) && (!(isnan(_726) || isnan(_726)));
                    if (_1116)
                    {
                        RayDesc _6ident = {float3(_476, _478, _481), 0.0f, float3(_759, _769, _726), _1082};
                        // Site 1 (console entry 0x9a8): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                        _1085.TraceRayInline(_48, 2u, 88u, _6ident);
                    }
                    uint _1122;
                    uint _1124;
                    uint _1125;
                    uint _1127;
                    uint _1129;
                    uint _1131;
                    uint _1133;
                    uint _1135;
                    uint _1137;
                    _1122 = 1176256512u;
                    _1124 = 0u;
                    _1125 = 0u;
                    _1127 = 1176256512u;
                    _1129 = 1176256512u;
                    _1131 = 1176256512u;
                    _1133 = 1176256512u;
                    _1135 = 0u;
                    _1137 = 31u;
                    uint _1128;
                    uint _1123;
                    uint _1126;
                    uint _1130;
                    uint _1132;
                    uint _1134;
                    uint _1136;
                    uint _1138;
                    uint _1140;
                    uint site1_count = 0u;
                    uint site1_cap = 0u;
                    uint _1139 = 0u;
                    for (;;)
                    {
                        bool _1142;
                        if (_1116)
                        {
                            bool _1141 = _1085.Proceed();
                            _1142 = _1141;
                        }
                        else
                        {
                            _1142 = false;
                        }
                        if (!(0u != uint(_1142)))
                        {
                            break;
                        }
                        // The title's stop (console 0xb64-0xb6c): the count past 0xfffe ends the walk with the cap flag
                        // all ones.
                        site1_count = site1_count + 1u;
                        if (site1_count > 65534u)
                        {
                            _1085.Abort();
                            site1_cap = 4294967295u;
                            break;
                        }
                        float _1310 = _1085.CandidateTriangleRayT();
                        bool _1311 = _1085.CandidateTriangleFrontFace();
                        uint _1312 = asuint(_1310);
                        uint _1314 = _1085.CandidateInstanceID();
                        uint _1315 = _1085.CandidateInstanceContributionToHitGroupIndex();
                        uint _1316 = _1085.CandidateGeometryIndex();
                        uint _1318 = _1085.CandidatePrimitiveIndex();
                        uint _1321 = ((_1316 << 8u) >> 8u) + (16777215u & _1315);
                        uint _1322 = _1321 * 116u;
                        uint _1328 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                        uint _1336 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1328, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _1337 = _1322 + _1336;
                        uint _1340 = min(_1328, 999999u);
                        uint _1347 = asuint(asfloat(heap_ByteAddressBuffer(_1340).Load<uint>((min(((_1337 < _1336) ? _1322 : _1337), 2147483584u) >> 2u) * 4 + 0)));
                        bool _1350 = 0u == (4096u & _1347);
                        uint _1462;
                        if (_1350)
                        {
                            uint _1351 = 2048u & _1347;
                            bool _1353 = 0u == _1351;
                            uint _1442;
                            uint _1443;
                            uint _1444;
                            uint _1445;
                            uint _1446;
                            uint _1447;
                            if (_1353)
                            {
                                uint _1354 = 245760u & _1347;
                                bool _1356 = 0u == _1354;
                                uint _1416;
                                uint _1417;
                                uint _1418;
                                uint _1419;
                                uint _1420;
                                uint _1421;
                                if (_1356)
                                {
                                    uint _1357 = _1322 + 4u;
                                    uint _1362 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                    uint _1370 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1362, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _1371 = _1357 + _1370;
                                    uint _1374 = min(_1362, 999999u);
                                    bool _1385 = 254u == (_1311 ? 254u : 255u);
                                    bool _1388 = 1u == (1u & (_1347 >> 9u));
                                    bool _1389 = 1u == (1u & (_1347 >> 8u));
                                    uint _1395 = (_1385 || (_1389 || (0u != ((asuint(asfloat(heap_ByteAddressBuffer(_1374).Load<uint>((min(((_1371 < _1370) ? _1357 : _1371), 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1347))))) ? 1176256512u : _1312;
                                    uint _1401 = _1129 | _1395;
                                    uint _1410;
                                    uint _1411;
                                    if (_1388 ? (!(_1310 < asfloat(_1122))) : true)
                                    {
                                        _1410 = _1137;
                                        _1411 = _1122;
                                    }
                                    else
                                    {
                                        _1410 = 1023u & _1314;
                                        _1411 = _1312;
                                    }
                                    _1416 = asuint(((_1401 & 2147483647u) == 0u) ? asfloat(_1401) : min(asfloat(_1129), asfloat(_1395)));
                                    _1417 = _1410;
                                    _1418 = _1135;
                                    _1419 = _1133;
                                    _1420 = (_1385 ? (!_1388) : (_1388 ? false : _1389)) ? 4294967295u : 0u;
                                    _1421 = _1411;
                                }
                                else
                                {
                                    _1416 = _1347;
                                    _1417 = _1321;
                                    _1418 = _1354;
                                    _1419 = 0u;
                                    _1420 = 0u;
                                    _1421 = _1139;
                                }
                                uint _6690;
                                uint _6691;
                                uint _6692;
                                uint _6693;
                                uint _6694;
                                uint _6695;
                                if (_1356)
                                {
                                    _6690 = _1416;
                                    _6691 = _1417;
                                    _6692 = _1418;
                                    _6693 = _1419;
                                    _6694 = _1420;
                                    _6695 = _1421;
                                }
                                else
                                {
                                    uint _1434;
                                    uint _1435;
                                    if ((_1310 < asfloat(_1133)) ? (!(0u == (131072u & _1416))) : true)
                                    {
                                        _1434 = _1135;
                                        _1435 = _1133;
                                    }
                                    else
                                    {
                                        _1434 = (_1417 | (_1318 << 15u)) | 16384u;
                                        _1435 = _1312;
                                    }
                                    _6690 = _1129;
                                    _6691 = _1137;
                                    _6692 = _1434;
                                    _6693 = _1435;
                                    _6694 = 0u;
                                    _6695 = _1122;
                                }
                                _1442 = _6690;
                                _1443 = _6691;
                                _1444 = _6692;
                                _1445 = _6693;
                                _1446 = _6694;
                                _1447 = _6695;
                            }
                            else
                            {
                                _1442 = _1347;
                                _1443 = _1321;
                                _1444 = _1351;
                                _1445 = 0u;
                                _1446 = 0u;
                                _1447 = _1139;
                            }
                            uint _6681;
                            uint _6682;
                            uint _6683;
                            uint _6684;
                            uint _6685;
                            uint _6686;
                            uint _6687;
                            uint _6688;
                            uint _6689;
                            if (_1353)
                            {
                                _6681 = _1447;
                                _6682 = _1125;
                                _6683 = _1442;
                                _6684 = _1131;
                                _6685 = _1445;
                                _6686 = _1444;
                                _6687 = _1443;
                                _6688 = _1446;
                                _6689 = _1447;
                            }
                            else
                            {
                                uint _1452;
                                uint _1453;
                                if (_1310 < asfloat(_1131))
                                {
                                    _1452 = 1u + (1023u & _1314);
                                    _1453 = _1312;
                                }
                                else
                                {
                                    _1452 = _1125;
                                    _1453 = _1131;
                                }
                                _6681 = _1122;
                                _6682 = _1452;
                                _6683 = _1129;
                                _6684 = _1453;
                                _6685 = _1133;
                                _6686 = _1135;
                                _6687 = _1137;
                                _6688 = 0u;
                                _6689 = _1122;
                            }
                            _1123 = _6681;
                            _1126 = _6682;
                            _1130 = _6683;
                            _1132 = _6684;
                            _1134 = _6685;
                            _1136 = _6686;
                            _1138 = _6687;
                            _1462 = _6688;
                            _1140 = _6689;
                        }
                        else
                        {
                            _1123 = _1122;
                            _1126 = _1125;
                            _1130 = _1129;
                            _1132 = _1131;
                            _1134 = _1133;
                            _1136 = _1135;
                            _1138 = _1137;
                            _1462 = 0u;
                            _1140 = _1139;
                        }
                        bool _1463 = !_1350;
                        uint _1466 = _1127 | _1312;
                        _1128 = _1463 ? asuint(((_1466 & 2147483647u) == 0u) ? asfloat(_1466) : min(asfloat(_1127), _1310)) : _1127;
                        if ((_1463 ? 0u : _1462) == 4294967295u)
                        {
                            _1085.CommitNonOpaqueTriangleHit();
                        }
                        _1122 = _1123;
                        _1124 = 1u;
                        _1125 = _1126;
                        _1127 = _1128;
                        _1129 = _1130;
                        _1131 = _1132;
                        _1133 = _1134;
                        _1135 = _1136;
                        _1137 = _1138;
                        _1139 = _1140;
                    }
                    uint _6574;
                    uint _6580;
                    uint _6586;
                    uint _6592;
                    uint _6598;
                    uint _6604;
                    uint _6610;
                    uint _6616;
                    uint _6622;
                    uint _6628;
                    uint _6634;
                    uint _6640;
                    uint _6646;
                    uint _6652;
                    uint _6658;
                    uint _6664;
                    uint _6670;
                    uint _6676;
                    bool _6712;
                    {
                        bool _1160;
                        float _1161;
                        bool _1162;
                        float _1163;
                        float _1164;
                        uint _1165;
                        uint _1166;
                        uint _1167;
                        uint _1168;
                        if (_1116)
                        {
                            uint _1146 = _1085.CommittedStatus();
                            float _1148 = _1085.CommittedRayT();
                            bool _1149 = false;
                            float2 _1151 = 0.0f.xx;
                            float2 _1153 = 0.0f.xx;
                            uint _1155 = 0u;
                            uint _1156 = 0u;
                            uint _1157 = 0u;
                            uint _1159 = 0u;
                            // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                            [branch] if (_1146 == 1u)
                            {
                                _1149 = _1085.CommittedTriangleFrontFace();
                                _1151 = _1085.CommittedTriangleBarycentrics();
                                _1153 = _1085.CommittedTriangleBarycentrics();
                                _1155 = _1085.CommittedInstanceContributionToHitGroupIndex();
                                _1156 = _1085.CommittedInstanceIndex();
                                _1157 = _1085.CommittedGeometryIndex();
                                _1159 = _1085.CommittedPrimitiveIndex();
                            }
                            _1160 = _1146 == 1u;
                            _1161 = _1148;
                            _1162 = _1149;
                            _1163 = _1151.x;
                            _1164 = _1153.y;
                            _1165 = _1155;
                            _1166 = _1156;
                            _1167 = _1157 << 8u;
                            _1168 = _1159;
                        }
                        else
                        {
                            _1160 = false;
                            _1161 = 0.0f;
                            _1162 = false;
                            _1163 = 0.0f;
                            _1164 = 0.0f;
                            _1165 = 0u;
                            _1166 = 0u;
                            _1167 = 0u;
                            _1168 = 0u;
                        }
                        uint _1174 = _1160 ? _1167 : 0u;
                        uint _1178 = uint(_1160);
                        uint _1179 = _1160 ? asuint(_1161) : _972;
                        uint _1180 = _1160 ? (_1162 ? 254u : 255u) : 0u;
                        uint _1181 = _1160 ? asuint(_1163) : 0u;
                        uint _1182 = _1160 ? asuint(_1164) : 0u;
                        float _1185 = asfloat(_1179);
                        uint _1188 = (asfloat(_1133) < _1185) ? _1135 : 0u;
                        bool _1192 = 0u != _1178;
                        // The walk's cap flag counts as a hit (0x14cc, 0x14d8), and the ray then takes the nearest back
                        // face for its result (0x1504, 0x1530).
                        bool _1196 = (4294967295u == site1_cap) || (0u != (_1192 ? ((4u > (4u & _1178)) ? 1u : 2u) : 0u));
                        uint _1197 = (asfloat(_1122) <= _1185) ? _1137 : 31u;
                        uint _1198 = uint(asfloat(_1127) <= _1185);
                        uint _1290;
                        uint _1291;
                        uint _1292;
                        uint _1293;
                        uint _1294;
                        uint _1295;
                        uint _1296;
                        uint _1297;
                        uint _1298;
                        uint _1299;
                        uint _1300;
                        uint _1301;
                        if (_1196 ? false : true)
                        {
                            _1290 = _1179;
                            _1291 = _1125;
                            _1292 = _1178;
                            _1293 = _1127;
                            _1294 = _1129;
                            _1295 = _1131;
                            _1296 = _1178;
                            _1297 = _1078;
                            _1298 = _1135;
                            _1299 = _1124;
                            _1300 = _1137;
                            _1301 = _727;
                        }
                        else
                        {
                            float _1202 = asfloat(_1129);
                            float _1203 = 9.9999997473787516355514526367188e-05f + _1202;
                            uint64_t _1206 = uint64_t(_1178 >> 3u) << 6ull;
                            uint _1208 = uint(_1206);
                            uint _1210 = uint(_1206 >> 32ull);
                            uint _1211 = _1208 + (_150 & 4294967040u);
                            uint _1216 = ((_79.z & 255u) + _1210) + uint(_1196 ? (_1211 < _1208) : false);
                            bool _1217 = (4294967295u == site1_cap) || (_1185 > _1203);
                            bool _1221 = _1196 ? (_1192 ? (!_1192) : true) : true;
                            uint _1223;
                            if (_1221)
                            {
                                _1223 = 0u;
                            }
                            else
                            {
                                _1223 = _1174 >> 8u;
                            }
                            uint _1224 = _1223 + (16777215u & (_1160 ? _1165 : 0u));
                            bool _1225 = _1196 ? _1217 : false;
                            uint _1237;
                            uint _1238;
                            uint _1239;
                            if (_1196 ? (_1192 ? _1217 : true) : true)
                            {
                                _1237 = _1225 ? 1023u : 0u;
                                _1238 = _1223;
                                _1239 = _727;
                            }
                            else
                            {
                                _1237 = _1174 >> 8u;
                                _1238 = _1210 + uint(_1196 ? (_1192 && (_1192 && (_1217 ? false : (_1208 < 0u)))) : false);
                                _1239 = _1210;
                            }
                            uint _1241 = _1179 | _1129;
                            uint _1247 = _1225 ? asuint(((_1241 & 2147483647u) == 0u) ? asfloat(_1241) : min(_1185, _1202)) : _1179;
                            uint _1250 = _1225 ? 0u : _1125;
                            uint _6696;
                            uint _6697;
                            uint _6698;
                            uint _6699;
                            uint _6700;
                            uint _6701;
                            uint _6702;
                            uint _6703;
                            uint _6704;
                            uint _6706;
                            uint _6707;
                            if (_1196 ? _1217 : true)
                            {
                                _6696 = _1247;
                                _6697 = _1250;
                                _6698 = _1237;
                                _6699 = _1225 ? 4294967295u : _1238;
                                _6700 = _1225 ? 4294967295u : _1129;
                                _6701 = _1182;
                                _6702 = _1181;
                                _6703 = _1225 ? 0u : _1211;
                                _6704 = _1224;
                                _6706 = _1216;
                                _6707 = _1239;
                            }
                            else
                            {
                                uint _1273;
                                uint _1274;
                                if (_1221)
                                {
                                    _1273 = 4294967295u;
                                    _1274 = _1216;
                                }
                                else
                                {
                                    uint _1255 = 7u & _1178;
                                    uint _1264 = (_1196 ? (_1192 && (_1192 && (_1217 ? false : (2u > _1255)))) : false) ? ((_1255 << 2u) + 52u) : 52u;
                                    _1273 = _1160 ? _1168 : 0u;
                                    _1274 = _1210 + uint(_1196 ? (_1192 && (_1192 && (_1217 ? false : ((_1264 + _1208) < _1264)))) : false);
                                }
                                _6696 = _1247;
                                _6697 = (_1196 ? (_1217 ? false : (asfloat(_1131) <= asfloat(_1247))) : false) ? _1250 : 0u;
                                _6698 = _1237;
                                _6699 = _1273;
                                _6700 = 65535u & (_1160 ? _1166 : 0u);
                                _6701 = _1182;
                                _6702 = _1181;
                                _6703 = uint(_1196 ? (_1217 ? false : (254u == _1180)) : false);
                                _6704 = _1224;
                                _6706 = _1274;
                                _6707 = _1239;
                            }
                            _1290 = _6696;
                            _1291 = _6697;
                            _1292 = _6698;
                            _1293 = _6699;
                            _1294 = _6700;
                            _1295 = _6701;
                            _1296 = _6702;
                            _1297 = _6703;
                            _1298 = _6704;
                            _1299 = 0u;
                            _1300 = _6706;
                            _1301 = _6707;
                        }
                        uint _6573;
                        uint _6579;
                        uint _6585;
                        uint _6591;
                        uint _6597;
                        uint _6603;
                        uint _6609;
                        uint _6615;
                        uint _6621;
                        uint _6627;
                        uint _6633;
                        uint _6639;
                        uint _6645;
                        uint _6651;
                        uint _6657;
                        uint _6663;
                        uint _6669;
                        uint _6675;
                        if (_1196)
                        {
                            _6573 = _1290;
                            _6579 = _1197;
                            _6585 = _1198;
                            _6591 = _1291;
                            _6597 = _1292;
                            _6603 = _1293;
                            _6609 = _1294;
                            _6615 = _1295;
                            _6621 = _1296;
                            _6627 = _1188;
                            _6633 = _1182;
                            _6639 = _1181;
                            _6645 = _1180;
                            _6651 = _1297;
                            _6657 = _1298;
                            _6663 = _1299;
                            _6669 = _1300;
                            _6675 = _1301;
                        }
                        else
                        {
                            float _1302 = asfloat(_1294);
                            bool _1303 = 10000.0f > _1302;
                            _6573 = _1303 ? _1294 : 3212836864u;
                            _6579 = _1197;
                            _6585 = _1198;
                            _6591 = 0u;
                            _6597 = _1303 ? 1023u : 4294967295u;
                            _6603 = 4294967295u;
                            _6609 = 4294967295u;
                            _6615 = 0u;
                            _6621 = 0u;
                            _6627 = _1188;
                            _6633 = _1182;
                            _6639 = _1181;
                            _6645 = _1180;
                            _6651 = 0u;
                            _6657 = 4294967295u;
                            _6663 = (10000.0f <= _1302) ? 4294967295u : 0u;
                            _6669 = _1300;
                            _6675 = _1301;
                        }
                        _6574 = _6573;
                        _6580 = _6579;
                        _6586 = _6585;
                        _6592 = _6591;
                        _6598 = _6597;
                        _6604 = _6603;
                        _6610 = _6609;
                        _6616 = _6615;
                        _6622 = _6621;
                        _6628 = _6627;
                        _6634 = _6633;
                        _6640 = _6639;
                        _6646 = _6645;
                        _6652 = _6651;
                        _6658 = _6657;
                        _6664 = _6663;
                        _6670 = _6669;
                        _6676 = _6675;
                        _6712 = true;
                    }
                    _6575 = _6574;
                    _6581 = _6580;
                    _6587 = _6586;
                    _6593 = _6592;
                    _6599 = _6598;
                    _6605 = _6604;
                    _6611 = _6610;
                    _6617 = _6616;
                    _6623 = _6622;
                    _6629 = _6628;
                    _6635 = _6634;
                    _6641 = _6640;
                    _6647 = _6646;
                    _6653 = _6652;
                    _6659 = _6658;
                    _6665 = _6664;
                    _6671 = _6670;
                    _6677 = _6676;
                    _6713 = _6712;
                }
                _6576 = _6575;
                _6582 = _6581;
                _6588 = _6587;
                _6594 = _6593;
                _6600 = _6599;
                _6606 = _6605;
                _6612 = _6611;
                _6618 = _6617;
                _6624 = _6623;
                _6630 = _6629;
                _6636 = _6635;
                _6642 = _6641;
                _6648 = _6647;
                _6654 = _6653;
                _6660 = _6659;
                _6666 = _6665;
                _6672 = _6671;
                _6678 = _6677;
                _6714 = _6713;
            }
            _6577 = _6576;
            _6583 = _6582;
            _6589 = _6588;
            _6595 = _6594;
            _6601 = _6600;
            _6607 = _6606;
            _6613 = _6612;
            _6619 = _6618;
            _6625 = _6624;
            _6631 = _6630;
            _6637 = _6636;
            _6643 = _6642;
            _6649 = _6648;
            _6655 = _6654;
            _6661 = _6660;
            _6667 = _6666;
            _6673 = _6672;
            _6679 = _6678;
            _6715 = _6714;
            _6717 = false;
        }
        _6578 = _6577;
        _6584 = _6583;
        _6590 = _6589;
        _6596 = _6595;
        _6602 = _6601;
        _6608 = _6607;
        _6614 = _6613;
        _6620 = _6619;
        _6626 = _6625;
        _6632 = _6631;
        _6638 = _6637;
        _6644 = _6643;
        _6650 = _6649;
        _6656 = _6655;
        _6662 = _6661;
        _6668 = _6667;
        _6674 = _6673;
        _6680 = _6679;
        _6716 = _6715;
        _6304 = _6717;
    }
    uint _1493;
    uint _1494;
    uint _1495;
    uint _1496;
    uint _1497;
    uint _1498;
    uint _1499;
    uint _1500;
    uint _1501;
    uint _1502;
    uint _1503;
    uint _1504;
    uint _1505;
    uint _1506;
    uint _1507;
    uint _1508;
    uint _1509;
    uint _1510;
    bool _6302;
    if (_6304)
    {
        _1493 = 3212836864u;
        _1494 = 31u;
        _1495 = 0u;
        _1496 = 0u;
        _1497 = 4294967295u;
        _1498 = 4294967295u;
        _1499 = 4294967295u;
        _1500 = 0u;
        _1501 = 0u;
        _1502 = 0u;
        _1503 = 0u;
        _1504 = 0u;
        _1505 = 0u;
        _1506 = 0u;
        _1507 = 4294967295u;
        _1508 = 4294967295u;
        _1509 = 0u;
        _1510 = 0u;
        _6302 = true;
    }
    else
    {
        _1493 = _6578;
        _1494 = _6584;
        _1495 = _6590;
        _1496 = _6596;
        _1497 = _6602;
        _1498 = _6608;
        _1499 = _6614;
        _1500 = _6620;
        _1501 = _6626;
        _1502 = _6632;
        _1503 = _6638;
        _1504 = _6644;
        _1505 = _6650;
        _1506 = _6656;
        _1507 = _6662;
        _1508 = _6668;
        _1509 = _6674;
        _1510 = _6680;
        _6302 = _6716;
    }
    if (_6302)
    {
        bool _1511 = 4294967295u == _1508;
        uint _2096;
        uint _2097;
        uint _2098;
        uint _2099;
        uint _2100;
        uint _2101;
        uint _2102;
        uint _2103;
        uint _2104;
        uint _2105;
        uint _2106;
        uint _2107;
        uint _2108;
        uint _2109;
        uint _2110;
        uint _2111;
        uint _2112;
        uint _2113;
        uint _2114;
        uint _2115;
        bool _6308;
        if (_1511)
        {
            float _1512 = asfloat(_972);
            float _1513 = 0.89999997615814208984375f * _1512;
            float _1516 = (_1512 == 0.0f) ? 0.0f : _1513;
            float _1518 = mad(_1516, _759, _476);
            uint _1519 = asuint(_1518);
            float _1520 = mad(_1516, _769, _478);
            uint _1521 = asuint(_1520);
            float _1522 = mad(_1516, _726, _481);
            uint _1523 = asuint(_1522);
            uint _1525 = (_1519 >> 23u) & 255u;
            bool _1529 = _1525 == 255u;
            bool _1530 = (_1519 & 8388607u) == 0u;
            uint _1535 = _1529 ? 9u : ((_1525 == 0u) ? (_1530 ? 6u : 7u) : 8u);
            uint _1542 = ((!_1530) && _1529) ? uint((_1519 & 4194304u) != 0u) : (((_1519 >> 31u) != 0u) ? (11u - _1535) : _1535);
            uint _1547 = (_1521 >> 23u) & 255u;
            bool _1551 = _1547 == 255u;
            bool _1552 = (_1521 & 8388607u) == 0u;
            uint _1557 = _1551 ? 9u : ((_1547 == 0u) ? (_1552 ? 6u : 7u) : 8u);
            uint _1564 = ((!_1552) && _1551) ? uint((_1521 & 4194304u) != 0u) : (((_1521 >> 31u) != 0u) ? (11u - _1557) : _1557);
            uint _1569 = (_1523 >> 23u) & 255u;
            bool _1573 = _1569 == 255u;
            bool _1574 = (_1523 & 8388607u) == 0u;
            uint _1579 = _1573 ? 9u : ((_1569 == 0u) ? (_1574 ? 6u : 7u) : 8u);
            uint _1586 = ((!_1574) && _1573) ? uint((_1523 & 4194304u) != 0u) : (((_1523 >> 31u) != 0u) ? (11u - _1579) : _1579);
            uint _2067;
            uint _2068;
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
            uint _2081;
            uint _2082;
            uint _2083;
            uint _2084;
            bool _6310;
            if ((((3u >> _1542) & 1u) != 0u) || ((((3u >> _1564) & 1u) != 0u) || (((3u >> _1586) & 1u) != 0u)))
            {
                _2067 = 3212836864u;
                _2068 = 4294967295u;
                _2069 = 4294967295u;
                _2070 = 4294967295u;
                _2071 = 0u;
                _2072 = 0u;
                _2073 = _1504;
                _2074 = _1505;
                _2075 = 0u;
                _2076 = 4294967295u;
                _2077 = _1521;
                _2078 = 0u;
                _2079 = 0u;
                _2080 = 0u;
                _2081 = 31u;
                _2082 = 4294967295u;
                _2083 = 0u;
                _2084 = 0u;
                _6310 = true;
            }
            else
            {
                uint _6461;
                uint _6466;
                uint _6471;
                uint _6476;
                uint _6481;
                uint _6486;
                uint _6491;
                uint _6496;
                uint _6501;
                uint _6506;
                uint _6511;
                uint _6516;
                uint _6521;
                uint _6526;
                uint _6531;
                uint _6536;
                uint _6541;
                uint _6546;
                bool _6723;
                if ((((516u >> _1564) & 1u) != 0u) || ((((516u >> _1542) & 1u) != 0u) || (((516u >> _1586) & 1u) != 0u)))
                {
                    _6461 = 3212836864u;
                    _6466 = 4294967295u;
                    _6471 = 4294967295u;
                    _6476 = 4294967295u;
                    _6481 = 0u;
                    _6486 = 0u;
                    _6491 = _1504;
                    _6496 = _1505;
                    _6501 = 0u;
                    _6506 = 4294967295u;
                    _6511 = _1521;
                    _6516 = 0u;
                    _6521 = 0u;
                    _6526 = 0u;
                    _6531 = 31u;
                    _6536 = 4294967295u;
                    _6541 = 0u;
                    _6546 = 0u;
                    _6723 = true;
                }
                else
                {
                    uint _1604 = (_770 >> 23u) & 255u;
                    bool _1608 = _1604 == 255u;
                    bool _1609 = (_770 & 8388607u) == 0u;
                    uint _1614 = _1608 ? 9u : ((_1604 == 0u) ? (_1609 ? 6u : 7u) : 8u);
                    uint _1621 = ((!_1609) && _1608) ? uint((_770 & 4194304u) != 0u) : (((_770 >> 31u) != 0u) ? (11u - _1614) : _1614);
                    uint _1626 = (_760 >> 23u) & 255u;
                    bool _1630 = _1626 == 255u;
                    bool _1631 = (_760 & 8388607u) == 0u;
                    uint _1636 = _1630 ? 9u : ((_1626 == 0u) ? (_1631 ? 6u : 7u) : 8u);
                    uint _1643 = ((!_1631) && _1630) ? uint((_760 & 4194304u) != 0u) : (((_760 >> 31u) != 0u) ? (11u - _1636) : _1636);
                    uint _1648 = (_727 >> 23u) & 255u;
                    bool _1652 = _1648 == 255u;
                    bool _1653 = (_727 & 8388607u) == 0u;
                    uint _1658 = _1652 ? 9u : ((_1648 == 0u) ? (_1653 ? 6u : 7u) : 8u);
                    uint _1665 = ((!_1653) && _1652) ? uint((_727 & 4194304u) != 0u) : (((_727 >> 31u) != 0u) ? (11u - _1658) : _1658);
                    uint _6460;
                    uint _6465;
                    uint _6470;
                    uint _6475;
                    uint _6480;
                    uint _6485;
                    uint _6490;
                    uint _6495;
                    uint _6500;
                    uint _6505;
                    uint _6510;
                    uint _6515;
                    uint _6520;
                    uint _6525;
                    uint _6530;
                    uint _6535;
                    uint _6540;
                    uint _6545;
                    bool _6722;
                    if ((((3u >> _1621) & 1u) != 0u) || ((((3u >> _1643) & 1u) != 0u) || (((3u >> _1665) & 1u) != 0u)))
                    {
                        _6460 = 3212836864u;
                        _6465 = 4294967295u;
                        _6470 = 4294967295u;
                        _6475 = 4294967295u;
                        _6480 = 0u;
                        _6485 = 0u;
                        _6490 = _1504;
                        _6495 = _1505;
                        _6500 = 0u;
                        _6505 = 4294967295u;
                        _6510 = _1521;
                        _6515 = 0u;
                        _6520 = 0u;
                        _6525 = 0u;
                        _6530 = 31u;
                        _6535 = 4294967295u;
                        _6540 = 0u;
                        _6545 = 0u;
                        _6722 = true;
                    }
                    else
                    {
                        uint _6459;
                        uint _6464;
                        uint _6469;
                        uint _6474;
                        uint _6479;
                        uint _6484;
                        uint _6489;
                        uint _6494;
                        uint _6499;
                        uint _6504;
                        uint _6509;
                        uint _6514;
                        uint _6519;
                        uint _6524;
                        uint _6529;
                        uint _6534;
                        uint _6539;
                        uint _6544;
                        bool _6721;
                        if ((((516u >> _1621) & 1u) != 0u) || ((((516u >> _1643) & 1u) != 0u) || (((516u >> _1665) & 1u) != 0u)))
                        {
                            _6459 = 3212836864u;
                            _6464 = 4294967295u;
                            _6469 = 4294967295u;
                            _6474 = 4294967295u;
                            _6479 = 0u;
                            _6484 = 0u;
                            _6489 = _1504;
                            _6494 = _1505;
                            _6499 = 0u;
                            _6504 = 4294967295u;
                            _6509 = _1521;
                            _6514 = 0u;
                            _6519 = 0u;
                            _6524 = 0u;
                            _6529 = 31u;
                            _6534 = 4294967295u;
                            _6539 = 0u;
                            _6544 = 0u;
                            _6721 = true;
                        }
                        else
                        {
                            uint _1692 = (_670 >= 0.0f) ? _671 : 1176256512u;
                            _66[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                            float _1695 = asfloat(_1692);
                            bool _1727 = ((((((0.0f <= _1695) && (!(isnan(_1518) || isnan(_1518)))) && (!(isnan(_1520) || isnan(_1520)))) && (!(isnan(_1522) || isnan(_1522)))) && (!(isnan(_759) || isnan(_759)))) && (!(isnan(_769) || isnan(_769)))) && (!(isnan(_726) || isnan(_726)));
                            if (_1727)
                            {
                                RayDesc _7ident = {float3(_1518, _1520, _1522), 0.0f, float3(_759, _769, _726), _1695};
                                // Site 2 (console entry 0x1a00): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x58; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                _1696.TraceRayInline(_48, 2u, 88u, _7ident);
                            }
                            uint _1732;
                            uint _1734;
                            uint _1736;
                            uint _1738;
                            uint _1740;
                            uint _1741;
                            uint _1743;
                            uint _1745;
                            uint _1747;
                            _1732 = 1176256512u;
                            _1734 = 1176256512u;
                            _1736 = 0u;
                            _1738 = 1176256512u;
                            _1740 = 0u;
                            _1741 = 1176256512u;
                            _1743 = 1176256512u;
                            _1745 = 0u;
                            _1747 = 31u;
                            uint _1742;
                            uint _1733;
                            uint _1735;
                            uint _1737;
                            uint _1739;
                            uint _1744;
                            uint _1746;
                            uint _1748;
                            uint _1750;
                            uint site2_count = 0u;
                            uint site2_cap = 0u;
                            uint _1749 = 0u;
                            for (;;)
                            {
                                bool _1752;
                                if (_1727)
                                {
                                    bool _1751 = _1696.Proceed();
                                    _1752 = _1751;
                                }
                                else
                                {
                                    _1752 = false;
                                }
                                if (!(0u != uint(_1752)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x1bbc-0x1bc4): the count past 0xfffe ends the walk with
                                // the cap flag all ones.
                                site2_count = site2_count + 1u;
                                if (site2_count > 65534u)
                                {
                                    _1696.Abort();
                                    site2_cap = 4294967295u;
                                    break;
                                }
                                float _1909 = _1696.CandidateTriangleRayT();
                                bool _1910 = _1696.CandidateTriangleFrontFace();
                                uint _1911 = asuint(_1909);
                                uint _1913 = _1696.CandidateInstanceID();
                                uint _1914 = _1696.CandidateInstanceContributionToHitGroupIndex();
                                uint _1915 = _1696.CandidateGeometryIndex();
                                uint _1917 = _1696.CandidatePrimitiveIndex();
                                uint _1920 = ((_1915 << 8u) >> 8u) + (16777215u & _1914);
                                uint _1921 = _1920 * 116u;
                                uint _1926 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                uint _1934 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1926, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1935 = _1921 + _1934;
                                uint _1938 = min(_1926, 999999u);
                                uint _1945 = asuint(asfloat(heap_ByteAddressBuffer(_1938).Load<uint>((min(((_1935 < _1934) ? _1921 : _1935), 2147483584u) >> 2u) * 4 + 0)));
                                bool _1947 = 0u == (4096u & _1945);
                                uint _2054;
                                if (_1947)
                                {
                                    uint _1948 = 2048u & _1945;
                                    bool _1949 = 0u == _1948;
                                    uint _2034;
                                    uint _2035;
                                    uint _2036;
                                    uint _2037;
                                    uint _2038;
                                    uint _2039;
                                    if (_1949)
                                    {
                                        uint _1950 = 245760u & _1945;
                                        bool _1951 = 0u == _1950;
                                        uint _2011;
                                        uint _2012;
                                        uint _2013;
                                        uint _2014;
                                        uint _2015;
                                        uint _2016;
                                        if (_1951)
                                        {
                                            uint _1952 = _1921 + 4u;
                                            uint _1957 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                            uint _1965 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1957, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _1966 = _1952 + _1965;
                                            uint _1969 = min(_1957, 999999u);
                                            bool _1980 = 254u == (_1910 ? 254u : 255u);
                                            bool _1983 = 1u == (1u & (_1945 >> 9u));
                                            bool _1984 = 1u == (1u & (_1945 >> 8u));
                                            uint _1990 = (_1980 || (_1984 || (0u != ((asuint(asfloat(heap_ByteAddressBuffer(_1969).Load<uint>((min(((_1966 < _1965) ? _1952 : _1966), 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _1945))))) ? 1176256512u : _1911;
                                            uint _1996 = _1734 | _1990;
                                            uint _2005;
                                            uint _2006;
                                            if (_1983 ? (!(_1909 < asfloat(_1732))) : true)
                                            {
                                                _2005 = _1747;
                                                _2006 = _1732;
                                            }
                                            else
                                            {
                                                _2005 = 1023u & _1913;
                                                _2006 = _1911;
                                            }
                                            _2011 = asuint(((_1996 & 2147483647u) == 0u) ? asfloat(_1996) : min(asfloat(_1734), asfloat(_1990)));
                                            _2012 = _2005;
                                            _2013 = _1745;
                                            _2014 = _1743;
                                            _2015 = (_1980 ? (!_1983) : (_1983 ? false : _1984)) ? 4294967295u : 0u;
                                            _2016 = _2006;
                                        }
                                        else
                                        {
                                            _2011 = _1945;
                                            _2012 = _1920;
                                            _2013 = _1950;
                                            _2014 = 0u;
                                            _2015 = 0u;
                                            _2016 = _1749;
                                        }
                                        uint _6556;
                                        uint _6557;
                                        uint _6558;
                                        uint _6559;
                                        uint _6560;
                                        uint _6561;
                                        if (_1951)
                                        {
                                            _6556 = _2011;
                                            _6557 = _2012;
                                            _6558 = _2013;
                                            _6559 = _2014;
                                            _6560 = _2015;
                                            _6561 = _2016;
                                        }
                                        else
                                        {
                                            uint _2026;
                                            uint _2027;
                                            if ((_1909 < asfloat(_1743)) ? (!(0u == (131072u & _2011))) : true)
                                            {
                                                _2026 = _1745;
                                                _2027 = _1743;
                                            }
                                            else
                                            {
                                                _2026 = (_2012 | (_1917 << 15u)) | 16384u;
                                                _2027 = _1911;
                                            }
                                            _6556 = _1734;
                                            _6557 = _1747;
                                            _6558 = _2026;
                                            _6559 = _2027;
                                            _6560 = 0u;
                                            _6561 = _1732;
                                        }
                                        _2034 = _6556;
                                        _2035 = _6557;
                                        _2036 = _6558;
                                        _2037 = _6559;
                                        _2038 = _6560;
                                        _2039 = _6561;
                                    }
                                    else
                                    {
                                        _2034 = _1945;
                                        _2035 = _1920;
                                        _2036 = _1948;
                                        _2037 = 0u;
                                        _2038 = 0u;
                                        _2039 = _1749;
                                    }
                                    uint _6547;
                                    uint _6548;
                                    uint _6549;
                                    uint _6550;
                                    uint _6551;
                                    uint _6552;
                                    uint _6553;
                                    uint _6554;
                                    uint _6555;
                                    if (_1949)
                                    {
                                        _6547 = _2039;
                                        _6548 = _2034;
                                        _6549 = _1736;
                                        _6550 = _1738;
                                        _6551 = _2037;
                                        _6552 = _2036;
                                        _6553 = _2035;
                                        _6554 = _2038;
                                        _6555 = _2039;
                                    }
                                    else
                                    {
                                        uint _2044;
                                        uint _2045;
                                        if (_1909 < asfloat(_1738))
                                        {
                                            _2044 = 1u + (1023u & _1913);
                                            _2045 = _1911;
                                        }
                                        else
                                        {
                                            _2044 = _1736;
                                            _2045 = _1738;
                                        }
                                        _6547 = _1732;
                                        _6548 = _1734;
                                        _6549 = _2044;
                                        _6550 = _2045;
                                        _6551 = _1743;
                                        _6552 = _1745;
                                        _6553 = _1747;
                                        _6554 = 0u;
                                        _6555 = _1732;
                                    }
                                    _1733 = _6547;
                                    _1735 = _6548;
                                    _1737 = _6549;
                                    _1739 = _6550;
                                    _1744 = _6551;
                                    _1746 = _6552;
                                    _1748 = _6553;
                                    _2054 = _6554;
                                    _1750 = _6555;
                                }
                                else
                                {
                                    _1733 = _1732;
                                    _1735 = _1734;
                                    _1737 = _1736;
                                    _1739 = _1738;
                                    _1744 = _1743;
                                    _1746 = _1745;
                                    _1748 = _1747;
                                    _2054 = 0u;
                                    _1750 = _1749;
                                }
                                bool _2055 = !_1947;
                                uint _2058 = _1741 | _1911;
                                _1742 = _2055 ? asuint(((_2058 & 2147483647u) == 0u) ? asfloat(_2058) : min(asfloat(_1741), _1909)) : _1741;
                                if ((_2055 ? 0u : _2054) == 4294967295u)
                                {
                                    _1696.CommitNonOpaqueTriangleHit();
                                }
                                _1732 = _1733;
                                _1734 = _1735;
                                _1736 = _1737;
                                _1738 = _1739;
                                _1740 = 1u;
                                _1741 = _1742;
                                _1743 = _1744;
                                _1745 = _1746;
                                _1747 = _1748;
                                _1749 = _1750;
                            }
                            uint _6458;
                            uint _6463;
                            uint _6468;
                            uint _6473;
                            uint _6478;
                            uint _6483;
                            uint _6488;
                            uint _6493;
                            uint _6498;
                            uint _6503;
                            uint _6508;
                            uint _6513;
                            uint _6518;
                            uint _6523;
                            uint _6528;
                            uint _6533;
                            uint _6538;
                            uint _6543;
                            bool _6720;
                            {
                                bool _1768;
                                float _1769;
                                bool _1770;
                                float _1771;
                                float _1772;
                                uint _1773;
                                uint _1774;
                                uint _1775;
                                uint _1776;
                                if (_1727)
                                {
                                    uint _1755 = _1696.CommittedStatus();
                                    float _1757 = _1696.CommittedRayT();
                                    bool _1758 = false;
                                    float2 _1759 = 0.0f.xx;
                                    float2 _1761 = 0.0f.xx;
                                    uint _1763 = 0u;
                                    uint _1764 = 0u;
                                    uint _1765 = 0u;
                                    uint _1767 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_1755 == 1u)
                                    {
                                        _1758 = _1696.CommittedTriangleFrontFace();
                                        _1759 = _1696.CommittedTriangleBarycentrics();
                                        _1761 = _1696.CommittedTriangleBarycentrics();
                                        _1763 = _1696.CommittedInstanceContributionToHitGroupIndex();
                                        _1764 = _1696.CommittedInstanceIndex();
                                        _1765 = _1696.CommittedGeometryIndex();
                                        _1767 = _1696.CommittedPrimitiveIndex();
                                    }
                                    _1768 = _1755 == 1u;
                                    _1769 = _1757;
                                    _1770 = _1758;
                                    _1771 = _1759.x;
                                    _1772 = _1761.y;
                                    _1773 = _1763;
                                    _1774 = _1764;
                                    _1775 = _1765 << 8u;
                                    _1776 = _1767;
                                }
                                else
                                {
                                    _1768 = false;
                                    _1769 = 0.0f;
                                    _1770 = false;
                                    _1771 = 0.0f;
                                    _1772 = 0.0f;
                                    _1773 = 0u;
                                    _1774 = 0u;
                                    _1775 = 0u;
                                    _1776 = 0u;
                                }
                                uint _1782 = _1768 ? _1775 : 0u;
                                uint _1785 = uint(_1768);
                                uint _1786 = _1768 ? asuint(_1769) : _1692;
                                uint _1787 = _1768 ? (_1770 ? 254u : 255u) : _1505;
                                uint _1788 = _1768 ? asuint(_1771) : _1504;
                                float _1792 = asfloat(_1786);
                                uint _1795 = (asfloat(_1743) < _1792) ? _1745 : 0u;
                                bool _1799 = 0u != _1785;
                                uint _1800 = uint(asfloat(_1741) <= _1792);
                                // The walk's cap flag counts as a hit (0x252c, 0x2530), and the ray then takes the
                                // nearest back face for its result (0x255c, 0x2588).
                                bool _1804 = (4294967295u == site2_cap) || (0u != (_1799 ? ((4u > (4u & _1785)) ? 1u : 2u) : 0u));
                                uint _1805 = (asfloat(_1732) <= _1792) ? _1747 : 31u;
                                uint _1882;
                                uint _1883;
                                uint _1884;
                                uint _1885;
                                uint _1886;
                                uint _1887;
                                uint _1888;
                                uint _1889;
                                uint _1890;
                                uint _1891;
                                uint _1892;
                                if (_1804 ? false : true)
                                {
                                    _1882 = _1786;
                                    _1883 = _1785;
                                    _1884 = _1732;
                                    _1885 = _1734;
                                    _1886 = _1785;
                                    _1887 = _1740;
                                    _1888 = _1521;
                                    _1889 = _1745;
                                    _1890 = _1740;
                                    _1891 = _1747;
                                    _1892 = _1519;
                                }
                                else
                                {
                                    float _1808 = asfloat(_1734);
                                    float _1809 = 9.9999997473787516355514526367188e-05f + _1808;
                                    uint64_t _1811 = uint64_t(_1785 >> 3u) << 6ull;
                                    uint _1812 = uint(_1811);
                                    uint _1814 = uint(_1811 >> 32ull);
                                    bool _1816 = (4294967295u == site2_cap) || (_1792 > _1809);
                                    uint _1817 = 52u | (_1812 + (_150 & 4294967040u));
                                    bool _1821 = _1804 ? (_1799 ? (!_1799) : true) : true;
                                    uint _1831;
                                    uint _1832;
                                    uint _1833;
                                    if (_1821)
                                    {
                                        _1831 = 0u;
                                        _1832 = _1747;
                                        _1833 = _1519;
                                    }
                                    else
                                    {
                                        _1831 = _1782 >> 8u;
                                        _1832 = 48u | _1812;
                                        _1833 = _1814 + uint(_1804 ? (_1799 && (_1799 && (_1812 < 0u))) : false);
                                    }
                                    uint _1834 = _1831 + (16777215u & (_1768 ? _1773 : 0u));
                                    bool _1835 = _1804 ? _1816 : false;
                                    uint _1847;
                                    uint _1848;
                                    uint _1849;
                                    uint _1850;
                                    if (_1804 ? (_1799 ? _1816 : true) : true)
                                    {
                                        _1847 = _1835 ? 1023u : 0u;
                                        _1848 = _1831;
                                        _1849 = _1832;
                                        _1850 = _1833;
                                    }
                                    else
                                    {
                                        _1847 = _1782 >> 8u;
                                        _1848 = _1814 + uint(_1804 ? (_1799 && (_1799 && (_1816 ? false : (_1812 < 0u)))) : false);
                                        _1849 = _1812;
                                        _1850 = _1814;
                                    }
                                    uint _1852 = _1786 | _1734;
                                    uint _1858 = _1835 ? asuint(((_1852 & 2147483647u) == 0u) ? asfloat(_1852) : min(_1792, _1808)) : _1786;
                                    uint _6562;
                                    uint _6563;
                                    uint _6564;
                                    uint _6565;
                                    uint _6566;
                                    uint _6567;
                                    uint _6568;
                                    uint _6569;
                                    uint _6571;
                                    uint _6572;
                                    if (_1804 ? _1816 : true)
                                    {
                                        _6562 = _1858;
                                        _6563 = _1847;
                                        _6564 = _1835 ? 4294967295u : _1848;
                                        _6565 = _1835 ? 4294967295u : _1734;
                                        _6566 = _1835 ? 0u : _1785;
                                        _6567 = _1834;
                                        _6568 = _1817;
                                        _6569 = _1835 ? 0u : _1745;
                                        _6571 = _1849;
                                        _6572 = _1850;
                                    }
                                    else
                                    {
                                        uint _1865;
                                        uint _1866;
                                        if (_1821)
                                        {
                                            _1865 = 4294967295u;
                                            _1866 = _1817;
                                        }
                                        else
                                        {
                                            _1865 = _1768 ? _1776 : 0u;
                                            _1866 = 0u;
                                        }
                                        _6562 = _1858;
                                        _6563 = _1847;
                                        _6564 = _1865;
                                        _6565 = 65535u & (_1768 ? _1774 : 0u);
                                        _6566 = uint(_1804 ? (_1816 ? false : (254u == _1787)) : false);
                                        _6567 = _1834;
                                        _6568 = _1866;
                                        _6569 = (_1804 ? (_1816 ? false : (asfloat(_1738) <= asfloat(_1858))) : false) ? _1736 : 0u;
                                        _6571 = _1849;
                                        _6572 = _1850;
                                    }
                                    _1882 = _6562;
                                    _1883 = _6563;
                                    _1884 = _6564;
                                    _1885 = _6565;
                                    _1886 = _6566;
                                    _1887 = _6567;
                                    _1888 = _6568;
                                    _1889 = _6569;
                                    _1890 = 0u;
                                    _1891 = _6571;
                                    _1892 = _6572;
                                }
                                uint _6457;
                                uint _6462;
                                uint _6467;
                                uint _6472;
                                uint _6477;
                                uint _6482;
                                uint _6487;
                                uint _6492;
                                uint _6497;
                                uint _6502;
                                uint _6507;
                                uint _6512;
                                uint _6517;
                                uint _6522;
                                uint _6527;
                                uint _6532;
                                uint _6537;
                                uint _6542;
                                if (_1804)
                                {
                                    _6457 = _1882;
                                    _6462 = _1883;
                                    _6467 = _1884;
                                    _6472 = _1885;
                                    _6477 = _1768 ? asuint(_1772) : _1503;
                                    _6482 = _1788;
                                    _6487 = _1788;
                                    _6492 = _1787;
                                    _6497 = _1886;
                                    _6502 = _1887;
                                    _6507 = _1888;
                                    _6512 = _1800;
                                    _6517 = _1795;
                                    _6522 = _1889;
                                    _6527 = _1805;
                                    _6532 = _1890;
                                    _6537 = _1891;
                                    _6542 = _1892;
                                }
                                else
                                {
                                    float _1893 = asfloat(_1885);
                                    bool _1894 = 10000.0f > _1893;
                                    _6457 = _1894 ? _1885 : 3212836864u;
                                    _6462 = _1894 ? 1023u : 4294967295u;
                                    _6467 = 4294967295u;
                                    _6472 = 4294967295u;
                                    _6477 = 0u;
                                    _6482 = 0u;
                                    _6487 = 0u;
                                    _6492 = _1787;
                                    _6497 = 0u;
                                    _6502 = 4294967295u;
                                    _6507 = _1888;
                                    _6512 = _1800;
                                    _6517 = _1795;
                                    _6522 = 0u;
                                    _6527 = _1805;
                                    _6532 = (10000.0f <= _1893) ? 4294967295u : 0u;
                                    _6537 = _1891;
                                    _6542 = _1892;
                                }
                                _6458 = _6457;
                                _6463 = _6462;
                                _6468 = _6467;
                                _6473 = _6472;
                                _6478 = _6477;
                                _6483 = _6482;
                                _6488 = _6487;
                                _6493 = _6492;
                                _6498 = _6497;
                                _6503 = _6502;
                                _6508 = _6507;
                                _6513 = _6512;
                                _6518 = _6517;
                                _6523 = _6522;
                                _6528 = _6527;
                                _6533 = _6532;
                                _6538 = _6537;
                                _6543 = _6542;
                                _6720 = true;
                            }
                            _6459 = _6458;
                            _6464 = _6463;
                            _6469 = _6468;
                            _6474 = _6473;
                            _6479 = _6478;
                            _6484 = _6483;
                            _6489 = _6488;
                            _6494 = _6493;
                            _6499 = _6498;
                            _6504 = _6503;
                            _6509 = _6508;
                            _6514 = _6513;
                            _6519 = _6518;
                            _6524 = _6523;
                            _6529 = _6528;
                            _6534 = _6533;
                            _6539 = _6538;
                            _6544 = _6543;
                            _6721 = _6720;
                        }
                        _6460 = _6459;
                        _6465 = _6464;
                        _6470 = _6469;
                        _6475 = _6474;
                        _6480 = _6479;
                        _6485 = _6484;
                        _6490 = _6489;
                        _6495 = _6494;
                        _6500 = _6499;
                        _6505 = _6504;
                        _6510 = _6509;
                        _6515 = _6514;
                        _6520 = _6519;
                        _6525 = _6524;
                        _6530 = _6529;
                        _6535 = _6534;
                        _6540 = _6539;
                        _6545 = _6544;
                        _6722 = _6721;
                    }
                    _6461 = _6460;
                    _6466 = _6465;
                    _6471 = _6470;
                    _6476 = _6475;
                    _6481 = _6480;
                    _6486 = _6485;
                    _6491 = _6490;
                    _6496 = _6495;
                    _6501 = _6500;
                    _6506 = _6505;
                    _6511 = _6510;
                    _6516 = _6515;
                    _6521 = _6520;
                    _6526 = _6525;
                    _6531 = _6530;
                    _6536 = _6535;
                    _6541 = _6540;
                    _6546 = _6545;
                    _6723 = _6722;
                }
                _2067 = _6461;
                _2068 = _6466;
                _2069 = _6471;
                _2070 = _6476;
                _2071 = _6481;
                _2072 = _6486;
                _2073 = _6491;
                _2074 = _6496;
                _2075 = _6501;
                _2076 = _6506;
                _2077 = _6511;
                _2078 = _6516;
                _2079 = _6521;
                _2080 = _6526;
                _2081 = _6531;
                _2082 = _6536;
                _2083 = _6541;
                _2084 = _6546;
                _6310 = _6723;
            }
            uint _6437;
            uint _6438;
            uint _6439;
            uint _6440;
            uint _6441;
            uint _6442;
            uint _6443;
            uint _6444;
            uint _6445;
            uint _6446;
            uint _6447;
            uint _6448;
            uint _6449;
            uint _6450;
            uint _6451;
            uint _6452;
            uint _6453;
            uint _6454;
            uint _6455;
            uint _6456;
            bool _6718;
            if (_6310)
            {
                _6437 = _2067;
                _6438 = (31u == _2081) ? _1494 : _2081;
                _6439 = (0u != _2078) ? _2078 : _1495;
                _6440 = (0u == _2080) ? _1496 : _2080;
                _6441 = _2068;
                _6442 = _2069;
                _6443 = _2070;
                _6444 = _2071;
                _6445 = _2072;
                _6446 = (0u == _2079) ? _1502 : _2079;
                _6447 = uint(!(4294967295u == _2082));
                _6448 = _2073;
                _6449 = _2074;
                _6450 = _2075;
                _6451 = _2076;
                _6452 = asuint(_1516);
                _6453 = _2077;
                _6454 = _2081;
                _6455 = _2083;
                _6456 = _2084;
                _6718 = true;
            }
            else
            {
                _6437 = _564;
                _6438 = _564;
                _6439 = _564;
                _6440 = _564;
                _6441 = _564;
                _6442 = _564;
                _6443 = _564;
                _6444 = _564;
                _6445 = _564;
                _6446 = _564;
                _6447 = _564;
                _6448 = _564;
                _6449 = _564;
                _6450 = _564;
                _6451 = _564;
                _6452 = _564;
                _6453 = _564;
                _6454 = _564;
                _6455 = _564;
                _6456 = _564;
                _6718 = false;
            }
            _2096 = _6437;
            _2097 = _6438;
            _2098 = _6439;
            _2099 = _6440;
            _2100 = _6441;
            _2101 = _6442;
            _2102 = _6443;
            _2103 = _6444;
            _2104 = _6445;
            _2105 = _6446;
            _2106 = _6447;
            _2107 = _6448;
            _2108 = _6449;
            _2109 = _6450;
            _2110 = _6451;
            _2111 = _6452;
            _2112 = _6453;
            _2113 = _6454;
            _2114 = _6455;
            _2115 = _6456;
            _6308 = _6718;
        }
        else
        {
            _2096 = _1493;
            _2097 = _1494;
            _2098 = _1495;
            _2099 = _1496;
            _2100 = _1497;
            _2101 = _1498;
            _2102 = _1499;
            _2103 = _1500;
            _2104 = _1501;
            _2105 = _1502;
            _2106 = _1503;
            _2107 = _1504;
            _2108 = _1505;
            _2109 = _1506;
            _2110 = _1507;
            _2111 = _1508;
            _2112 = _1509;
            _2113 = _1510;
            _2114 = 0u;
            _2115 = 0u;
            _6308 = true;
        }
        if (_6308)
        {
            bool _2116 = !_1511;
            uint _2117 = _2116 ? 0u : _2111;
            bool _2119 = 0u != (_2116 ? 1u : _2106);
            float _2122 = asfloat(_2117) + asfloat(_2096);
            uint _2124 = _2119 ? asuint(_2122) : _2096;
            uint _2125 = uint(_2119);
            uint _3257;
            uint _3258;
            uint _3259;
            uint _3260;
            uint _3261;
            uint _3262;
            uint _3263;
            bool _6314;
            if (31u != _2097)
            {
                uint _2135 = asuint(asfloat(table_lists.Load<uint>((min((((_100 + 480u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _2136 = min(_2135, 999999u);
                uint _2145 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2135, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                float _2146 = 1.0f / _726;
                uint _2152 = _2097 * 4u;
                uint _2153 = _2152 + _2145;
                uint _2161 = asuint(asfloat(heap_ByteAddressBuffer(_2136).Load<uint>((min(((_2153 < _2145) ? _2152 : _2153), 2147483584u) >> 2u) * 4 + 0)));
                uint _2166 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                uint _2167 = min(_2166, 999999u);
                uint _2176 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2166, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _2177 = 1588u + _2176;
                uint _2186 = 1592u + _2176;
                uint _2195 = 1596u + _2176;
                uint _2204 = 1600u + _2176;
                float _2212 = asfloat(heap_ByteAddressBuffer(_2167).Load<uint>((min(((_2204 < _2176) ? 1600u : _2204), 2147483584u) >> 2u) * 4 + 0));
                uint _2213 = 1680u + _2176;
                float _2224 = (-0.0f) - _481;
                uint _2226 = 65535u & _2161;
                float _2227 = _223 + mad(spvUnpackHalf2x16(_2161).x, 1.0f, _2224);
                float _2228 = asfloat(((0.0f < _726) || (0.0f > _726)) ? asuint(_2146) : 0u);
                float _2229 = _2227 * _2228;
                float _2233 = ((_2227 == 0.0f) || (_2228 == 0.0f)) ? 0.0f : _2229;
                uint _2234 = asuint(_2233);
                float _2242 = (((953267991u | _2234) & 2147483647u) == 0u) ? asfloat(953267991u & _2234) : max(9.9999997473787516355514526367188e-05f, _2233);
                float _2243 = mad(_2242, _759, _476);
                uint _2244 = asuint(_2243);
                float _2245 = mad(_2242, _769, _478);
                uint _2246 = asuint(_2245);
                float _2247 = mad(_2242, _726, _481);
                uint _2251 = asuint(mad(_2212, _2245, asfloat(heap_ByteAddressBuffer(_2167).Load<uint>((min(((_2186 < _2176) ? 1592u : _2186), 2147483584u) >> 2u) * 4 + 0))));
                uint _2256;
                uint _2258;
                uint _2262;
                _2256 = 0u;
                _2258 = asuint(mad(asfloat(heap_ByteAddressBuffer(_2167).Load<uint>((min(((_2213 < _2176) ? 1680u : _2213), 2147483584u) >> 2u) * 4 + 0)), _2247, asfloat(heap_ByteAddressBuffer(_2167).Load<uint>((min(((_2195 < _2176) ? 1596u : _2195), 2147483584u) >> 2u) * 4 + 0))));
                _2262 = asuint(mad(_2212, _2243, asfloat(heap_ByteAddressBuffer(_2167).Load<uint>((min(((_2177 < _2176) ? 1588u : _2177), 2147483584u) >> 2u) * 4 + 0))));
                bool _6316;
                uint _2254 = 0u;
                uint _2260 = _2251;
                float _2264;
                float _2267;
                float _2270;
                uint _2273;
                uint _2274;
                uint _2275;
                bool _2278;
                for (;;)
                {
                    _2264 = asfloat(_2262);
                    _2267 = asfloat(_2260);
                    _2270 = asfloat(_2258);
                    _2273 = 2147483647u & _2262;
                    _2274 = 2147483647u & _2260;
                    _2275 = 2147483647u & _2258;
                    _2278 = (abs(_2264) >= 1.0f) ? false : ((abs(_2267) >= 1.0f) ? false : (!(abs(_2270) >= 1.0f)));
                    uint _2307;
                    if (_2278)
                    {
                        _2307 = 0u;
                    }
                    else
                    {
                        uint _2283 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _2284 = min(_2283, 999999u);
                        uint _2293 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2283, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2294 = 1840u + _2293;
                        _2307 = ((asuint(asfloat(heap_ByteAddressBuffer(_2284).Load<uint>((min(((_2294 < _2293) ? 1840u : _2294), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _2256) ? 4294967295u : 0u;
                    }
                    if (4294967295u == _2307)
                    {
                        uint _2257 = _2256 + 1u;
                        uint _5902 = _2257 << 4u;
                        uint _5903 = _5902 + 1588u;
                        uint _5904 = _5902 + 1680u;
                        uint _5909 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _5910 = min(_5909, 999999u);
                        uint _5919 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5909, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5920 = _5903 + _5919;
                        uint _5928 = _5903 + 4u;
                        uint _5929 = _5928 + _5919;
                        uint _5937 = _5903 + 8u;
                        uint _5938 = _5937 + _5919;
                        uint _5946 = _5903 + 12u;
                        uint _5947 = _5946 + _5919;
                        float _5954 = asfloat(heap_ByteAddressBuffer(_5910).Load<uint>((min(((_5947 < _5919) ? _5946 : _5947), 2147483584u) >> 2u) * 4 + 0));
                        uint _5955 = _5904 + _5919;
                        uint _2255 = _2254 + 1u;
                        if (_2255 < 4096u)
                        {
                            _2254 = _2255;
                            _2256 = _2257;
                            _2258 = asuint(mad(asfloat(heap_ByteAddressBuffer(_5910).Load<uint>((min(((_5955 < _5919) ? _5904 : _5955), 2147483584u) >> 2u) * 4 + 0)), _2247, asfloat(heap_ByteAddressBuffer(_5910).Load<uint>((min(((_5938 < _5919) ? _5937 : _5938), 2147483584u) >> 2u) * 4 + 0))));
                            _2260 = asuint(mad(_5954, _2245, asfloat(heap_ByteAddressBuffer(_5910).Load<uint>((min(((_5929 < _5919) ? _5928 : _5929), 2147483584u) >> 2u) * 4 + 0))));
                            _2262 = asuint(mad(_5954, _2243, asfloat(heap_ByteAddressBuffer(_5910).Load<uint>((min(((_5920 < _5919) ? _5903 : _5920), 2147483584u) >> 2u) * 4 + 0))));
                            continue;
                        }
                        else
                        {
                            _6316 = false;
                            break;
                        }
                    }
                    else
                    {
                        _6316 = true;
                        break;
                    }
                }
                uint _6363;
                uint _6365;
                uint _6367;
                uint _6369;
                uint _6371;
                uint _6373;
                uint _6375;
                bool _6725;
                if (_6316)
                {
                    uint _2602;
                    uint _2603;
                    uint _2604;
                    if ((1.0f < asfloat(_2273)) || ((1.0f < asfloat(_2274)) || (1.0f < asfloat(_2275))))
                    {
                        _2602 = _2258;
                        _2603 = _2114;
                        _2604 = _2262;
                    }
                    else
                    {
                        uint _2321 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _2322 = min(_2321, 999999u);
                        uint _2331 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2321, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2332 = 1420u + _2331;
                        uint _2341 = asuint(asfloat(heap_ByteAddressBuffer(_2322).Load<uint>((min(((_2332 < _2331) ? 1420u : _2332), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2342 = 1424u + _2331;
                        uint _2351 = asuint(asfloat(heap_ByteAddressBuffer(_2322).Load<uint>((min(((_2342 < _2331) ? 1424u : _2342), 2147483584u) >> 2u) * 4 + 0)));
                        float _2352 = mad(_2270, 0.5f, 0.5f);
                        float _2353 = mad(_2264, 0.5f, 0.5f);
                        float _2354 = float(_2351);
                        float _2355 = float(_2341);
                        float _2356 = mad(_2354, _2352, -0.5f);
                        float _2358 = _2354 * _2352;
                        float _2362 = ((_2354 == 0.0f) || (_2352 == 0.0f)) ? 0.0f : _2358;
                        float _2363 = mad(_2267, 0.5f, 0.5f);
                        uint _2365 = uint(int(_2356));
                        float _2367 = _2355 * _2363;
                        bool _2368 = _2355 == 0.0f;
                        float _2371 = (_2368 || (_2363 == 0.0f)) ? 0.0f : _2367;
                        uint _2372 = asuint(_2371);
                        uint _2373 = uint(int(mad(_2355, _2353, -0.5f)));
                        float _2374 = _2355 * _2353;
                        float _2377 = (_2368 || (_2353 == 0.0f)) ? 0.0f : _2374;
                        uint _2378 = uint(int(mad(_2355, _2363, -0.5f)));
                        uint _2533;
                        uint _2384;
                        uint _2386;
                        uint _2388;
                        uint _2390;
                        uint _2379 = 0u;
                        uint _2381 = 0u;
                        uint _2383 = 4294967295u;
                        uint _2385 = 4294967295u;
                        uint _2387 = 4294967295u;
                        uint _2389 = 0u;
                        bool _2392;
                        uint _2393;
                        bool _2394;
                        bool _2395;
                        bool _2397;
                        for (;;)
                        {
                            _2392 = _2341 <= _2378;
                            _2393 = (_2381 >> 2u) + _2373;
                            _2394 = _2351 <= _2365;
                            _2395 = _2341 <= _2393;
                            _2397 = _2392 || (_2394 || _2395);
                            uint _2436;
                            uint _2437;
                            uint _2438;
                            uint _2439;
                            if (_2397)
                            {
                                _2436 = _2383;
                                _2437 = _2385;
                                _2438 = _2387;
                                _2439 = _2389;
                            }
                            else
                            {
                                uint _6433;
                                uint _6434;
                                uint _6435;
                                uint _6436;
                                if (int(4294967295u) < int((_2365 | _2393) | _2378))
                                {
                                    float _2402 = 0.5f - _2371;
                                    float _2404 = 0.5f - _2377;
                                    float _2405 = 0.5f - _2362;
                                    float _2406 = _2402 + float(int(_2378));
                                    float _2408 = _2404 + float(int(_2393));
                                    float _2409 = _2406 * _2406;
                                    float _2412 = _2405 + float(int(_2365));
                                    float _2415 = rsqrt(mad(_2412, _2412, mad(_2408, _2408, (_2406 == 0.0f) ? 0.0f : _2409)));
                                    float _2416 = _2415 * _2412;
                                    float _2421 = clamp(((_2415 == 0.0f) || (_2412 == 0.0f)) ? 0.0f : _2416, 0.0f, 1.0f);
                                    uint _2422 = asuint(_2421);
                                    float _2423 = asfloat(_2389);
                                    bool _2424 = _2421 > _2423;
                                    _6433 = _2424 ? _2365 : _2383;
                                    _6434 = _2424 ? _2378 : _2385;
                                    _6435 = _2424 ? _2393 : _2387;
                                    _6436 = asuint((((_2422 | _2389) & 2147483647u) == 0u) ? asfloat(_2422 & _2389) : max(_2421, _2423));
                                }
                                else
                                {
                                    _6433 = _2383;
                                    _6434 = _2385;
                                    _6435 = _2387;
                                    _6436 = _2389;
                                }
                                _2436 = _6433;
                                _2437 = _6434;
                                _2438 = _6435;
                                _2439 = _6436;
                            }
                            uint _2440 = 1u + _2365;
                            bool _2441 = _2351 <= _2440;
                            uint _2482;
                            uint _2483;
                            uint _2484;
                            uint _2485;
                            if (_2392 || (_2395 || _2441))
                            {
                                _2482 = _2436;
                                _2483 = _2437;
                                _2484 = _2438;
                                _2485 = _2439;
                            }
                            else
                            {
                                uint _6429;
                                uint _6430;
                                uint _6431;
                                uint _6432;
                                if (int(4294967295u) < int((_2440 | _2393) | _2378))
                                {
                                    float _2448 = 0.5f - _2371;
                                    float _2450 = 0.5f - _2377;
                                    float _2451 = 0.5f - _2362;
                                    float _2452 = _2448 + float(int(_2378));
                                    float _2454 = _2450 + float(int(_2393));
                                    float _2455 = _2452 * _2452;
                                    float _2458 = _2451 + float(int(_2440));
                                    float _2461 = rsqrt(mad(_2458, _2458, mad(_2454, _2454, (_2452 == 0.0f) ? 0.0f : _2455)));
                                    float _2462 = _2461 * _2458;
                                    float _2467 = clamp(((_2461 == 0.0f) || (_2458 == 0.0f)) ? 0.0f : _2462, 0.0f, 1.0f);
                                    uint _2468 = asuint(_2467);
                                    float _2469 = asfloat(_2439);
                                    bool _2470 = _2467 > _2469;
                                    _6429 = _2470 ? _2440 : _2436;
                                    _6430 = _2470 ? _2378 : _2437;
                                    _6431 = _2470 ? _2393 : _2438;
                                    _6432 = asuint((((_2468 | _2439) & 2147483647u) == 0u) ? asfloat(_2468 & _2439) : max(_2467, _2469));
                                }
                                else
                                {
                                    _6429 = _2436;
                                    _6430 = _2437;
                                    _6431 = _2438;
                                    _6432 = _2439;
                                }
                                _2482 = _6429;
                                _2483 = _6430;
                                _2484 = _6431;
                                _2485 = _6432;
                            }
                            uint _2486 = 1u + _2378;
                            bool _2488 = _2341 <= _2486;
                            uint _2529;
                            uint _2530;
                            uint _2531;
                            uint _2532;
                            if (_2394 || (_2395 || _2488))
                            {
                                _2529 = _2482;
                                _2530 = _2483;
                                _2531 = _2484;
                                _2532 = _2485;
                            }
                            else
                            {
                                uint _6425;
                                uint _6426;
                                uint _6427;
                                uint _6428;
                                if (int(4294967295u) < int((_2365 | _2393) | _2486))
                                {
                                    float _2495 = 0.5f - _2371;
                                    float _2497 = 0.5f - _2377;
                                    float _2498 = 0.5f - _2362;
                                    float _2499 = _2495 + float(int(_2486));
                                    float _2501 = _2497 + float(int(_2393));
                                    float _2502 = _2499 * _2499;
                                    float _2505 = _2498 + float(int(_2365));
                                    float _2508 = rsqrt(mad(_2505, _2505, mad(_2501, _2501, (_2499 == 0.0f) ? 0.0f : _2502)));
                                    float _2509 = _2508 * _2505;
                                    float _2514 = clamp(((_2508 == 0.0f) || (_2505 == 0.0f)) ? 0.0f : _2509, 0.0f, 1.0f);
                                    uint _2515 = asuint(_2514);
                                    float _2516 = asfloat(_2485);
                                    bool _2517 = _2514 > _2516;
                                    _6425 = _2517 ? _2365 : _2482;
                                    _6426 = _2517 ? _2486 : _2483;
                                    _6427 = _2517 ? _2393 : _2484;
                                    _6428 = asuint((((_2515 | _2485) & 2147483647u) == 0u) ? asfloat(_2515 & _2485) : max(_2514, _2516));
                                }
                                else
                                {
                                    _6425 = _2482;
                                    _6426 = _2483;
                                    _6427 = _2484;
                                    _6428 = _2485;
                                }
                                _2529 = _6425;
                                _2530 = _6426;
                                _2531 = _6427;
                                _2532 = _6428;
                            }
                            _2533 = (_2381 + 1u) + 1u;
                            if (_2395 || (_2441 || _2488))
                            {
                                _2384 = _2529;
                                _2386 = _2530;
                                _2388 = _2531;
                                _2390 = _2532;
                            }
                            else
                            {
                                uint _6421;
                                uint _6422;
                                uint _6423;
                                uint _6424;
                                if (int(4294967295u) < int((_2440 | _2393) | _2486))
                                {
                                    float _2540 = 0.5f - _2371;
                                    float _2542 = 0.5f - _2377;
                                    float _2543 = 0.5f - _2362;
                                    float _2544 = _2540 + float(int(_2486));
                                    float _2546 = _2542 + float(int(_2393));
                                    float _2547 = _2544 * _2544;
                                    float _2550 = _2543 + float(int(_2440));
                                    float _2553 = rsqrt(mad(_2550, _2550, mad(_2546, _2546, (_2544 == 0.0f) ? 0.0f : _2547)));
                                    float _2554 = _2553 * _2550;
                                    float _2559 = clamp(((_2553 == 0.0f) || (_2550 == 0.0f)) ? 0.0f : _2554, 0.0f, 1.0f);
                                    uint _2560 = asuint(_2559);
                                    float _2561 = asfloat(_2532);
                                    bool _2562 = _2559 > _2561;
                                    _6421 = _2562 ? _2440 : _2529;
                                    _6422 = _2562 ? _2486 : _2530;
                                    _6423 = _2562 ? _2393 : _2531;
                                    _6424 = asuint((((_2560 | _2532) & 2147483647u) == 0u) ? asfloat(_2560 & _2532) : max(_2559, _2561));
                                }
                                else
                                {
                                    _6421 = _2529;
                                    _6422 = _2530;
                                    _6423 = _2531;
                                    _6424 = _2532;
                                }
                                _2384 = _6421;
                                _2386 = _6422;
                                _2388 = _6423;
                                _2390 = _6424;
                            }
                            uint _2382 = (_2533 + 1u) + 1u;
                            uint _2380 = _2379 + 1u;
                            if ((_2382 == 8u) || (_2380 >= 4096u))
                            {
                                break;
                            }
                            else
                            {
                                _2379 = _2380;
                                _2381 = _2382;
                                _2383 = _2384;
                                _2385 = _2386;
                                _2387 = _2388;
                                _2389 = _2390;
                                continue;
                            }
                        }
                        uint _6418;
                        uint _6419;
                        uint _6420;
                        if (4294967295u != _2388)
                        {
                            uint _2587 = _2384 + (((_2341 * uint(float(_2256))) * _2341) * _2351);
                            heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_510 >> 2u) * 4 + 0))), 999999u))[min(((_2587 + (_2351 * _2386)) + ((_2351 * _2388) * _2341)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                            _6418 = _2587;
                            _6419 = _2372;
                            _6420 = _2373;
                        }
                        else
                        {
                            _6418 = asuint(_2356);
                            _6419 = _2372;
                            _6420 = _2373;
                        }
                        _2602 = _6418;
                        _2603 = _6419;
                        _2604 = _6420;
                    }
                    float _2605 = 0.3333333432674407958984375f * _2245;
                    float _2609 = 0.3333333432674407958984375f * _2243;
                    bool _2610 = _2243 == 0.0f;
                    float _2612 = round((_2245 == 0.0f) ? 0.0f : _2605);
                    float _2613 = round(_2610 ? 0.0f : _2609);
                    float _2614 = 3.0f * _2612;
                    float _2617 = (_2612 == 0.0f) ? 0.0f : _2614;
                    float _2618 = 3.0f * _2613;
                    float _2620 = (_2613 == 0.0f) ? 0.0f : _2618;
                    float _2621 = _2617 * _2617;
                    uint _3237;
                    uint _3238;
                    uint _3239;
                    uint _3240;
                    uint _3241;
                    bool _6318;
                    if (400.0f > mad(_2247, _2247, mad(_2620, _2620, (_2617 == 0.0f) ? 0.0f : _2621)))
                    {
                        uint _2632 = asuint(asfloat(table_lists.Load<uint>((_191 >> 2u) * 4 + 0)));
                        bool _2634 = (_2632 >> 31u) != 0u;
                        uint _2637 = _2634 ? (_2632 << 4u) : 0u;
                        uint _2638 = min((_2634 ? 606783u : _2632), 999999u);
                        uint _2643 = min((_2637 + 352u), 2147483584u) >> 2u;
                        float4 _2656 = asfloat(uint4(heap_ByteAddressBuffer(_2638).Load<uint>(_2643 * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2643 + 1u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2643 + 2u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2643 + 3u) * 4 + 0)));
                        float _2657 = _2656.x;
                        float _2658 = _2656.y;
                        float _2659 = _2656.z;
                        float _2660 = _2656.w;
                        uint _2664 = min((_2637 + 368u), 2147483584u) >> 2u;
                        float4 _2677 = asfloat(uint4(heap_ByteAddressBuffer(_2638).Load<uint>(_2664 * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2664 + 1u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2664 + 2u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2664 + 3u) * 4 + 0)));
                        uint _2685 = min((_2637 + 384u), 2147483584u) >> 2u;
                        float4 _2698 = asfloat(uint4(heap_ByteAddressBuffer(_2638).Load<uint>(_2685 * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2685 + 1u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2685 + 2u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2685 + 3u) * 4 + 0)));
                        uint _2706 = min((_2637 + 400u), 2147483584u) >> 2u;
                        float4 _2719 = asfloat(uint4(heap_ByteAddressBuffer(_2638).Load<uint>(_2706 * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2706 + 1u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2706 + 2u) * 4 + 0), heap_ByteAddressBuffer(_2638).Load<uint>((_2706 + 3u) * 4 + 0)));
                        float _2724 = _2660 * _2243;
                        float _2728 = _2659 * _2243;
                        float _2736 = _2719.w + mad(_2698.w, _2247, mad(_2677.w, _2245, ((_2660 == 0.0f) || _2610) ? 0.0f : _2724));
                        float _2737 = _2719.z + mad(_2698.z, _2247, mad(_2677.z, _2245, ((_2659 == 0.0f) || _2610) ? 0.0f : _2728));
                        float _2738 = 1.0f / _2736;
                        float _2739 = _2737 * _2738;
                        bool _2741 = _2738 == 0.0f;
                        uint _6381;
                        uint _6387;
                        uint _6393;
                        uint _6399;
                        uint _6405;
                        bool _6731;
                        if (0.0f < (((_2737 == 0.0f) || _2741) ? 0.0f : _2739))
                        {
                            float _2745 = _2657 * _2243;
                            float _2749 = _2658 * _2243;
                            float _2757 = _2719.x + mad(_2698.x, _2247, mad(_2677.x, _2245, ((_2657 == 0.0f) || _2610) ? 0.0f : _2745));
                            float _2758 = _2719.y + mad(_2698.y, _2247, mad(_2677.y, _2245, ((_2658 == 0.0f) || _2610) ? 0.0f : _2749));
                            float _2759 = _2757 * _2738;
                            float _2763 = _2758 * _2738;
                            float _2767 = mad(((_2757 == 0.0f) || _2741) ? 0.0f : _2759, 0.5f, 0.5f);
                            uint _2768 = asuint(_2767);
                            float _2769 = mad(((_2758 == 0.0f) || _2741) ? 0.0f : _2763, -0.5f, 0.5f);
                            uint _2770 = asuint(_2769);
                            uint _6380;
                            uint _6386;
                            uint _6392;
                            uint _6398;
                            uint _6404;
                            bool _6730;
                            if ((clamp(((_2768 & 2147483647u) == 0u) ? _2767 : max(_2767, _2767), 0.0f, 1.0f) == _2767) ? (!(clamp(((_2770 & 2147483647u) == 0u) ? _2769 : max(_2769, _2769), 0.0f, 1.0f) == _2769)) : true)
                            {
                                _6380 = _2770;
                                _6386 = _2768;
                                _6392 = _2602;
                                _6398 = _2603;
                                _6404 = _2604;
                                _6730 = true;
                            }
                            else
                            {
                                uint _2789 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                uint _2790 = min(_2789, 999999u);
                                uint _2799 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2789, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2800 = 1200u + _2799;
                                uint _2809 = 1204u + _2799;
                                uint _2818 = 1208u + _2799;
                                uint _2827 = 1212u + _2799;
                                float _2835 = asfloat(heap_ByteAddressBuffer(_2790).Load<uint>((min(((_2827 < _2799) ? 1212u : _2827), 2147483584u) >> 2u) * 4 + 0));
                                uint _2836 = 1292u + _2799;
                                uint _2848 = asuint(mad(asfloat(heap_ByteAddressBuffer(_2790).Load<uint>((min(((_2836 < _2799) ? 1292u : _2836), 2147483584u) >> 2u) * 4 + 0)), _2247, asfloat(heap_ByteAddressBuffer(_2790).Load<uint>((min(((_2818 < _2799) ? 1208u : _2818), 2147483584u) >> 2u) * 4 + 0))));
                                uint _2850 = asuint(mad(_2835, _2617, asfloat(heap_ByteAddressBuffer(_2790).Load<uint>((min(((_2809 < _2799) ? 1204u : _2809), 2147483584u) >> 2u) * 4 + 0))));
                                uint _2853;
                                uint _2855;
                                _2853 = 0u;
                                _2855 = asuint(mad(_2835, _2620, asfloat(heap_ByteAddressBuffer(_2790).Load<uint>((min(((_2800 < _2799) ? 1200u : _2800), 2147483584u) >> 2u) * 4 + 0))));
                                uint _2904;
                                bool _6320;
                                uint _2851 = 0u;
                                uint _2857 = _2848;
                                uint _2859 = _2850;
                                float _2861;
                                float _2864;
                                float _2867;
                                uint _2872;
                                bool _2875;
                                for (;;)
                                {
                                    _2861 = asfloat(_2855);
                                    bool _2863 = abs(_2861) > 1.0f;
                                    _2864 = asfloat(_2859);
                                    bool _2866 = abs(_2864) > 1.0f;
                                    _2867 = asfloat(_2857);
                                    bool _2869 = abs(_2867) > 1.0f;
                                    _2872 = (_2863 || (_2866 || _2869)) ? 4294967295u : 0u;
                                    _2875 = _2863 ? false : (_2866 ? false : (!_2869));
                                    if (_2875)
                                    {
                                        _2904 = 0u;
                                    }
                                    else
                                    {
                                        uint _2880 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                        uint _2881 = min(_2880, 999999u);
                                        uint _2890 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2880, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _2891 = 1836u + _2890;
                                        _2904 = ((asuint(asfloat(heap_ByteAddressBuffer(_2881).Load<uint>((min(((_2891 < _2890) ? 1836u : _2891), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _2853) ? 4294967295u : 0u;
                                    }
                                    if (4294967295u == _2904)
                                    {
                                        uint _2854 = _2853 + 1u;
                                        uint _3172 = _2854 << 4u;
                                        uint _3173 = _3172 + 1200u;
                                        uint _3174 = _3172 + 1292u;
                                        uint _3179 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                        uint _3180 = min(_3179, 999999u);
                                        uint _3189 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3179, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _3190 = _3173 + _3189;
                                        uint _3198 = _3173 + 4u;
                                        uint _3199 = _3198 + _3189;
                                        uint _3207 = _3173 + 8u;
                                        uint _3208 = _3207 + _3189;
                                        uint _3216 = _3173 + 12u;
                                        uint _3217 = _3216 + _3189;
                                        float _3224 = asfloat(heap_ByteAddressBuffer(_3180).Load<uint>((min(((_3217 < _3189) ? _3216 : _3217), 2147483584u) >> 2u) * 4 + 0));
                                        uint _3225 = _3174 + _3189;
                                        uint _2852 = _2851 + 1u;
                                        if (_2852 < 4096u)
                                        {
                                            _2851 = _2852;
                                            _2853 = _2854;
                                            _2855 = asuint(mad(_3224, _2620, asfloat(heap_ByteAddressBuffer(_3180).Load<uint>((min(((_3190 < _3189) ? _3173 : _3190), 2147483584u) >> 2u) * 4 + 0))));
                                            _2857 = asuint(mad(asfloat(heap_ByteAddressBuffer(_3180).Load<uint>((min(((_3225 < _3189) ? _3174 : _3225), 2147483584u) >> 2u) * 4 + 0)), _2247, asfloat(heap_ByteAddressBuffer(_3180).Load<uint>((min(((_3208 < _3189) ? _3207 : _3208), 2147483584u) >> 2u) * 4 + 0))));
                                            _2859 = asuint(mad(_3224, _2617, asfloat(heap_ByteAddressBuffer(_3180).Load<uint>((min(((_3199 < _3189) ? _3198 : _3199), 2147483584u) >> 2u) * 4 + 0))));
                                            continue;
                                        }
                                        else
                                        {
                                            _6320 = false;
                                            break;
                                        }
                                    }
                                    else
                                    {
                                        _6320 = true;
                                        break;
                                    }
                                }
                                uint _6379;
                                uint _6385;
                                uint _6391;
                                uint _6397;
                                uint _6403;
                                bool _6729;
                                if (_6320)
                                {
                                    uint _6378;
                                    uint _6384;
                                    uint _6390;
                                    uint _6396;
                                    uint _6402;
                                    if (4294967295u == _2872)
                                    {
                                        _6378 = _2855;
                                        _6384 = _2853;
                                        _6390 = _2904;
                                        _6396 = _2603;
                                        _6402 = _2604;
                                    }
                                    else
                                    {
                                        uint _2911 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                        uint _2912 = min(_2911, 999999u);
                                        uint _2921 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2911, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _2922 = 1032u + _2921;
                                        uint _2930 = asuint(asfloat(heap_ByteAddressBuffer(_2912).Load<uint>((min(((_2922 < _2921) ? 1032u : _2922), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _2931 = 1036u + _2921;
                                        uint _2939 = asuint(asfloat(heap_ByteAddressBuffer(_2912).Load<uint>((min(((_2931 < _2921) ? 1036u : _2931), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _2947 = min((((_100 + 2912u) >> 5u) << 2u), 2147483584u);
                                        float _2948 = float(_2930);
                                        float _2950 = mad(_2948, mad(_2864, 0.5f, 0.5f), -0.5f);
                                        uint _2951 = asuint(_2950);
                                        uint _2954 = uint(int(_2950));
                                        uint _2955 = uint(int(mad(_2948, mad(_2861, 0.5f, 0.5f), -0.5f)));
                                        uint _2956 = uint(int(mad(float(_2939), mad(_2867, 0.5f, 0.5f), -0.5f)));
                                        bool _2958 = _2930 <= _2954;
                                        bool _2959 = _2930 <= _2955;
                                        bool _2960 = _2939 <= _2956;
                                        uint _2961 = uint(float(_2853));
                                        uint _2987;
                                        if (_2958 || (_2959 || _2960))
                                        {
                                            _2987 = _2904;
                                        }
                                        else
                                        {
                                            uint _6417;
                                            if (int(4294967295u) < int((_2956 | _2955) | _2954))
                                            {
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min((((_2956 + (((_2930 * _2961) * _2930) * _2939)) + (_2939 * _2954)) + ((_2939 * _2955) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6417 = 2u;
                                            }
                                            else
                                            {
                                                _6417 = _2904;
                                            }
                                            _2987 = _6417;
                                        }
                                        uint _2988 = 1u + _2956;
                                        bool _2989 = _2939 <= _2988;
                                        uint _3014;
                                        if (_2958 || (_2959 || _2989))
                                        {
                                            _3014 = _2987;
                                        }
                                        else
                                        {
                                            uint _6416;
                                            if (int(4294967295u) < int((_2988 | _2955) | _2954))
                                            {
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min((((_2988 + (((_2930 * _2961) * _2930) * _2939)) + (_2939 * _2954)) + ((_2939 * _2955) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6416 = 2u;
                                            }
                                            else
                                            {
                                                _6416 = _2987;
                                            }
                                            _3014 = _6416;
                                        }
                                        uint _3015 = 1u + _2954;
                                        bool _3016 = _2930 <= _3015;
                                        uint _3041;
                                        uint _3042;
                                        if (_2959 || (_2960 || _3016))
                                        {
                                            _3041 = _3014;
                                            _3042 = _2603;
                                        }
                                        else
                                        {
                                            uint _6414;
                                            uint _6415;
                                            if (int(4294967295u) < int((_2956 | _2955) | _3015))
                                            {
                                                uint _3028 = _2956 + (((_2930 * _2961) * _2930) * _2939);
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min(((_3028 + (_2939 * _3015)) + ((_2939 * _2955) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6414 = 2u;
                                                _6415 = _3028;
                                            }
                                            else
                                            {
                                                _6414 = _3014;
                                                _6415 = _2603;
                                            }
                                            _3041 = _6414;
                                            _3042 = _6415;
                                        }
                                        uint _3067;
                                        uint _3068;
                                        if (_2959 || (_2989 || _3016))
                                        {
                                            _3067 = _3041;
                                            _3068 = _3042;
                                        }
                                        else
                                        {
                                            uint _6412;
                                            uint _6413;
                                            if (int(4294967295u) < int((_2988 | _2955) | _3015))
                                            {
                                                uint _3054 = _2988 + (((_2930 * _2961) * _2930) * _2939);
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min(((_3054 + (_2939 * _3015)) + ((_2939 * _2955) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6412 = 2u;
                                                _6413 = _3054;
                                            }
                                            else
                                            {
                                                _6412 = _3041;
                                                _6413 = _3042;
                                            }
                                            _3067 = _6412;
                                            _3068 = _6413;
                                        }
                                        uint _3069 = 1u + _2955;
                                        bool _3070 = _2930 <= _3069;
                                        uint _3095;
                                        uint _3096;
                                        if (_2958 || (_2960 || _3070))
                                        {
                                            _3095 = _3067;
                                            _3096 = _3068;
                                        }
                                        else
                                        {
                                            uint _6410;
                                            uint _6411;
                                            if (int(4294967295u) < int((_2956 | _3069) | _2954))
                                            {
                                                uint _3082 = _2956 + (((_2930 * _2961) * _2930) * _2939);
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min(((_3082 + (_2939 * _2954)) + ((_2939 * _3069) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6410 = 2u;
                                                _6411 = _3082;
                                            }
                                            else
                                            {
                                                _6410 = _3067;
                                                _6411 = _3068;
                                            }
                                            _3095 = _6410;
                                            _3096 = _6411;
                                        }
                                        uint _3121;
                                        uint _3122;
                                        if (_2958 || (_2989 || _3070))
                                        {
                                            _3121 = _3095;
                                            _3122 = _3096;
                                        }
                                        else
                                        {
                                            uint _6408;
                                            uint _6409;
                                            if (int(4294967295u) < int((_2988 | _3069) | _2954))
                                            {
                                                uint _3107 = ((_2930 * _2961) * _2930) * _2939;
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min((((_2988 + _3107) + (_2939 * _2954)) + ((_2939 * _3069) * _2930)), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6408 = 2u;
                                                _6409 = _3107;
                                            }
                                            else
                                            {
                                                _6408 = _3095;
                                                _6409 = _3096;
                                            }
                                            _3121 = _6408;
                                            _3122 = _6409;
                                        }
                                        bool _3123 = _3016 || _3070;
                                        uint _3147;
                                        uint _3148;
                                        if (_2960 || _3123)
                                        {
                                            _3147 = _2951;
                                            _3148 = _3121;
                                        }
                                        else
                                        {
                                            uint _6406;
                                            uint _6407;
                                            if (int(4294967295u) < int((_2956 | _3069) | _3015))
                                            {
                                                uint _3136 = ((_2956 + (((_2930 * _2961) * _2930) * _2939)) + (_2939 * _3015)) + ((_2939 * _3069) * _2930);
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min(_3136, 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6406 = _3136;
                                                _6407 = 2u;
                                            }
                                            else
                                            {
                                                _6406 = _2951;
                                                _6407 = _3121;
                                            }
                                            _3147 = _6406;
                                            _3148 = _6407;
                                        }
                                        uint _6377;
                                        uint _6383;
                                        uint _6389;
                                        uint _6395;
                                        uint _6401;
                                        if (_2989 || _3123)
                                        {
                                            _6377 = _3147;
                                            _6383 = _2988;
                                            _6389 = _3148;
                                            _6395 = _3122;
                                            _6401 = _2956;
                                        }
                                        else
                                        {
                                            uint _3151 = (_2988 | _3069) | _3015;
                                            uint _6376;
                                            uint _6382;
                                            uint _6388;
                                            uint _6394;
                                            uint _6400;
                                            if (int(4294967295u) < int(_3151))
                                            {
                                                uint _3157 = (_2939 * _3069) * _2930;
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_2947 >> 2u) * 4 + 0))), 999999u))[min((((_2988 + (((_2930 * _2961) * _2930) * _2939)) + (_2939 * _3015)) + _3157), 134217727u)] = 2.8025969286496341418474591665798e-45f.xxxx;
                                                _6376 = _3157;
                                                _6382 = _2988;
                                                _6388 = _3148;
                                                _6394 = _3122;
                                                _6400 = _2956;
                                            }
                                            else
                                            {
                                                _6376 = _3151;
                                                _6382 = _2988;
                                                _6388 = _3148;
                                                _6394 = _3122;
                                                _6400 = _2956;
                                            }
                                            _6377 = _6376;
                                            _6383 = _6382;
                                            _6389 = _6388;
                                            _6395 = _6394;
                                            _6401 = _6400;
                                        }
                                        _6378 = _6377;
                                        _6384 = _6383;
                                        _6390 = _6389;
                                        _6396 = _6395;
                                        _6402 = _6401;
                                    }
                                    _6379 = _6378;
                                    _6385 = _6384;
                                    _6391 = _6390;
                                    _6397 = _6396;
                                    _6403 = _6402;
                                    _6729 = true;
                                }
                                else
                                {
                                    _6379 = _564;
                                    _6385 = _564;
                                    _6391 = _564;
                                    _6397 = _564;
                                    _6403 = _564;
                                    _6729 = false;
                                }
                                _6380 = _6379;
                                _6386 = _6385;
                                _6392 = _6391;
                                _6398 = _6397;
                                _6404 = _6403;
                                _6730 = _6729;
                            }
                            _6381 = _6380;
                            _6387 = _6386;
                            _6393 = _6392;
                            _6399 = _6398;
                            _6405 = _6404;
                            _6731 = _6730;
                        }
                        else
                        {
                            _6381 = _2246;
                            _6387 = _2244;
                            _6393 = _2602;
                            _6399 = _2603;
                            _6405 = _2604;
                            _6731 = true;
                        }
                        _3237 = _6381;
                        _3238 = _6387;
                        _3239 = _6393;
                        _3240 = _6399;
                        _3241 = _6405;
                        _6318 = _6731;
                    }
                    else
                    {
                        _3237 = _2246;
                        _3238 = _2244;
                        _3239 = _2602;
                        _3240 = _2603;
                        _3241 = _2604;
                        _6318 = true;
                    }
                    uint _6362;
                    uint _6364;
                    uint _6366;
                    uint _6368;
                    uint _6370;
                    uint _6372;
                    uint _6374;
                    bool _6724;
                    if (_6318)
                    {
                        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_99 + 416u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(_338, 134217727u)] = asfloat(_2226).xxxx;
                        _6362 = _3237;
                        _6364 = _3238;
                        _6366 = _2226;
                        _6368 = _2226;
                        _6370 = _3239;
                        _6372 = _3240;
                        _6374 = _3241;
                        _6724 = true;
                    }
                    else
                    {
                        _6362 = _564;
                        _6364 = _564;
                        _6366 = _564;
                        _6368 = _564;
                        _6370 = _564;
                        _6372 = _564;
                        _6374 = _564;
                        _6724 = false;
                    }
                    _6363 = _6362;
                    _6365 = _6364;
                    _6367 = _6366;
                    _6369 = _6368;
                    _6371 = _6370;
                    _6373 = _6372;
                    _6375 = _6374;
                    _6725 = _6724;
                }
                else
                {
                    _6363 = _564;
                    _6365 = _564;
                    _6367 = _564;
                    _6369 = _564;
                    _6371 = _564;
                    _6373 = _564;
                    _6375 = _564;
                    _6725 = false;
                }
                _3257 = _6363;
                _3258 = _6365;
                _3259 = _6367;
                _3260 = _6369;
                _3261 = _6371;
                _3262 = _6373;
                _3263 = _6375;
                _6314 = _6725;
            }
            else
            {
                _3257 = _2107;
                _3258 = _2108;
                _3259 = _2117;
                _3260 = _2112;
                _3261 = _2113;
                _3262 = _2114;
                _3263 = _2115;
                _6314 = true;
            }
            if (_6314)
            {
                bool _3264 = 0u == _2125;
                bool _3265 = 1023u == _2100;
                bool _3266 = !_3265;
                uint _4317;
                uint _4318;
                uint _4319;
                uint _4320;
                uint _4321;
                if (_3264 ? false : _3266)
                {
                    _4317 = _2105;
                    _4318 = _2109;
                    _4319 = _2110;
                    _4320 = _3259;
                    _4321 = _3260;
                }
                else
                {
                    uint _4166;
                    uint _4167;
                    uint _4168;
                    uint _4169;
                    uint _4170;
                    if (_3264)
                    {
                        uint _6353;
                        uint _6355;
                        uint _6357;
                        if (1u == (1u & (_2105 >> 14u)))
                        {
                            uint _3274 = (16383u & _2105) * 116u;
                            uint _3279 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                            uint _3287 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3279, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _3288 = _3274 + _3287;
                            uint _3291 = min(_3279, 999999u);
                            uint _6352;
                            uint _6354;
                            uint _6356;
                            if (1u == (1u & (asuint(asfloat(heap_ByteAddressBuffer(_3291).Load<uint>((min(((_3288 < _3287) ? _3274 : _3288), 2147483584u) >> 2u) * 4 + 0))) >> 16u)))
                            {
                                uint _3302 = _3274 + 12u;
                                uint _3307 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                uint _3315 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3307, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3316 = _3302 + _3315;
                                uint _3319 = min(_3307, 999999u);
                                uint _3327 = _3274 + 16u;
                                uint _3328 = _3327 + _3315;
                                uint _3339 = min(((asuint(asfloat(heap_ByteAddressBuffer(_3319).Load<uint>((min(((_3316 < _3315) ? _3302 : _3316), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _3341 = min(_3339, 999999u);
                                uint _3345 = min((min(_3339, 2097151u) << 2u), 2147483584u);
                                uint _3352 = min(asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0))), 2147483584u) >> 2u;
                                float2 _3359 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>(_3352 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((_3352 + 1u) * 4 + 0)));
                                uint _3369 = ((asuint(_3359.x) << 4u) & 2097136u) | 12u;
                                uint _3372 = _3369 + (262140u & (_2105 >> 13u));
                                uint _3377 = asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0)));
                                uint _3378 = _3372 + _3377;
                                uint _3386 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((min(((_3378 < _3377) ? _3372 : _3378), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3395 = asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0)));
                                uint _3396 = 12u + (32752u & (_3386 >> 17u));
                                uint _3397 = _3396 + _3395;
                                uint _3401 = min(((_3397 < _3395) ? _3396 : _3397), 2147483584u) >> 2u;
                                float2 _3408 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>(_3401 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((_3401 + 1u) * 4 + 0)));
                                uint _3422 = (_3369 + (asuint(_3359.y) << 2u)) + ((((asuint(_3408.x) << 2u) & 65536u) | (65535u & asuint(_3408.y))) << 1u);
                                uint _3424 = _3422 + (254u & (_3386 << 1u));
                                uint _3425 = 2147483644u & _3424;
                                uint _3431 = asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0)));
                                uint _3432 = _3425 + _3431;
                                uint _3440 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((min(((_3432 < _3431) ? _3425 : _3432), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3447 = _3422 + (254u & (_3386 >> 6u));
                                uint _3450 = 2147483644u & _3447;
                                uint _3455 = asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0)));
                                uint _3456 = _3450 + _3455;
                                uint _3464 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((min(((_3456 < _3455) ? _3450 : _3456), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3471 = _3422 + (254u & (_3386 >> 13u));
                                uint _3473 = 2147483644u & _3471;
                                uint _3479 = asuint(asfloat(view_shifts.Load<uint>((_3345 >> 2u) * 4 + 0)));
                                uint _3480 = _3473 + _3479;
                                uint _3488 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3341)).Load<uint>((min(((_3480 < _3479) ? _3473 : _3480), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3489 = _3274 + 108u;
                                uint _3495 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                uint _3503 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3495, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3504 = _3489 + _3503;
                                uint _3507 = min(_3495, 999999u);
                                uint _3519 = asuint(asfloat(heap_ByteAddressBuffer(_3507).Load<uint>((min(((_3504 < _3503) ? _3489 : _3504), 2147483584u) >> 2u) * 4 + 0))) * 48u;
                                uint _3524 = asuint(asfloat(table_lists.Load<uint>((_149 >> 2u) * 4 + 0)));
                                uint _3532 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3524, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3533 = _3519 + _3532;
                                uint _3536 = min(_3524, 999999u);
                                uint _3549 = min(((asuint(asfloat(heap_ByteAddressBuffer(_3319).Load<uint>((min(((_3328 < _3315) ? _3327 : _3328), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _3550 = min(_3549, 999999u);
                                uint _3554 = min((min(_3549, 2097151u) << 2u), 2147483584u);
                                uint _3559 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                uint _3560 = 12u + _3559;
                                uint _3568 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3560 < _3559) ? 12u : _3560), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3570 = _3568 >> 7u;
                                uint _3571 = 15u & _3568;
                                uint _3574 = 33554428u & _3570;
                                bool _3576 = 2u == _3571;
                                uint _3578 = ((60u & (_3568 >> 3u)) << 8u) >> 8u;
                                uint _3580 = (((1u == (1u & (_3424 >> 1u))) ? (_3440 >> 16u) : (65535u & _3440)) << 8u) >> 8u;
                                uint _3582 = (_3578 * _3580) + _3574;
                                uint _3604;
                                uint _3605;
                                if (_3576)
                                {
                                    uint _3587 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3588 = _3582 + _3587;
                                    uint _3592 = min(((_3588 < _3587) ? _3582 : _3588), 2147483584u) >> 2u;
                                    float2 _3599 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>(_3592 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((_3592 + 1u) * 4 + 0)));
                                    _3604 = asuint(_3599.x);
                                    _3605 = asuint(_3599.y);
                                }
                                else
                                {
                                    _3604 = _3570;
                                    _3605 = _3571;
                                }
                                uint _3660;
                                uint _3661;
                                uint _3662;
                                if (_3576)
                                {
                                    _3660 = _3604;
                                    _3661 = _3605;
                                    _3662 = _3261;
                                }
                                else
                                {
                                    uint _3610 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3611 = 124u + _3610;
                                    float _3619 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3611 < _3610) ? 124u : _3611), 2147483584u) >> 2u) * 4 + 0));
                                    uint _3624 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3625 = _3582 + _3624;
                                    uint _3633 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3625 < _3624) ? _3582 : _3625), 2147483584u) >> 2u) * 4 + 0)));
                                    float _3638 = float(int(uint(int((_3633 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3640 = max(_3638, -1.0f);
                                    float _3647 = float(int(uint(int(((_3633 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3648 = max(_3647, -1.0f);
                                    float _3649 = _3640 * _3619;
                                    bool _3651 = _3619 == 0.0f;
                                    float _3655 = _3648 * _3619;
                                    _3660 = asuint(((_3640 == 0.0f) || _3651) ? 0.0f : _3649);
                                    _3661 = asuint(((_3648 == 0.0f) || _3651) ? 0.0f : _3655);
                                    _3662 = asuint(_3640);
                                }
                                uint _3664 = (((1u == (1u & (_3447 >> 1u))) ? (_3464 >> 16u) : (65535u & _3464)) << 8u) >> 8u;
                                uint _3666 = (_3578 * _3664) + _3574;
                                uint _3688;
                                uint _3689;
                                if (_3576)
                                {
                                    uint _3671 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3672 = _3666 + _3671;
                                    uint _3676 = min(((_3672 < _3671) ? _3666 : _3672), 2147483584u) >> 2u;
                                    float2 _3683 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>(_3676 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((_3676 + 1u) * 4 + 0)));
                                    _3688 = asuint(_3683.x);
                                    _3689 = asuint(_3683.y);
                                }
                                else
                                {
                                    _3688 = _3262;
                                    _3689 = _3263;
                                }
                                uint _3742;
                                uint _3743;
                                uint _3744;
                                if (_3576)
                                {
                                    _3742 = _3662;
                                    _3743 = _3688;
                                    _3744 = _3689;
                                }
                                else
                                {
                                    uint _3694 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3695 = 124u + _3694;
                                    float _3702 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3695 < _3694) ? 124u : _3695), 2147483584u) >> 2u) * 4 + 0));
                                    uint _3708 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3709 = _3666 + _3708;
                                    uint _3717 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3709 < _3708) ? _3666 : _3709), 2147483584u) >> 2u) * 4 + 0)));
                                    float _3722 = float(int(uint(int((_3717 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3723 = max(_3722, -1.0f);
                                    float _3729 = float(int(uint(int(((_3717 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3730 = max(_3729, -1.0f);
                                    float _3731 = _3723 * _3702;
                                    bool _3733 = _3702 == 0.0f;
                                    float _3737 = _3730 * _3702;
                                    _3742 = asuint(_3702);
                                    _3743 = asuint(((_3723 == 0.0f) || _3733) ? 0.0f : _3731);
                                    _3744 = asuint(((_3730 == 0.0f) || _3733) ? 0.0f : _3737);
                                }
                                float _3747 = asfloat(_3743) + asfloat(_3660);
                                float _3750 = asfloat(_3744) + asfloat(_3661);
                                uint _3752 = (((1u == (1u & (_3471 >> 1u))) ? (_3488 >> 16u) : (65535u & _3488)) << 8u) >> 8u;
                                uint _3754 = (_3578 * _3752) + _3574;
                                uint _3776;
                                uint _3777;
                                if (_3576)
                                {
                                    uint _3759 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3760 = _3754 + _3759;
                                    uint _3764 = min(((_3760 < _3759) ? _3754 : _3760), 2147483584u) >> 2u;
                                    float2 _3771 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>(_3764 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((_3764 + 1u) * 4 + 0)));
                                    _3776 = asuint(_3771.x);
                                    _3777 = asuint(_3771.y);
                                }
                                else
                                {
                                    _3776 = _3666;
                                    _3777 = _3742;
                                }
                                uint _3829;
                                uint _3830;
                                if (_3576)
                                {
                                    _3829 = _3776;
                                    _3830 = _3777;
                                }
                                else
                                {
                                    uint _3782 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3783 = 124u + _3782;
                                    float _3790 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3783 < _3782) ? 124u : _3783), 2147483584u) >> 2u) * 4 + 0));
                                    uint _3795 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                    uint _3796 = _3754 + _3795;
                                    uint _3804 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3796 < _3795) ? _3754 : _3796), 2147483584u) >> 2u) * 4 + 0)));
                                    float _3809 = float(int(uint(int((_3804 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3810 = max(_3809, -1.0f);
                                    float _3816 = float(int(uint(int(((_3804 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _3817 = max(_3816, -1.0f);
                                    float _3818 = _3810 * _3790;
                                    bool _3820 = _3790 == 0.0f;
                                    float _3824 = _3817 * _3790;
                                    _3829 = asuint(((_3810 == 0.0f) || _3820) ? 0.0f : _3818);
                                    _3830 = asuint(((_3817 == 0.0f) || _3820) ? 0.0f : _3824);
                                }
                                uint _3831 = _3274 + 52u;
                                uint _3836 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                uint _3844 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3836, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3845 = _3831 + _3844;
                                uint _3848 = min(_3836, 999999u);
                                float _3862 = _3747 + asfloat(_3829);
                                float _3864 = _3750 + asfloat(_3830);
                                float _3865 = 0.3333333432674407958984375f * _3862;
                                float _3868 = 0.3333333432674407958984375f * _3864;
                                float4 _3880 = heap_Texture2D_float4(NonUniformResourceIndex(min(min(((asuint(asfloat(heap_ByteAddressBuffer(_3848).Load<uint>((min(((_3845 < _3844) ? _3831 : _3845), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u), 999999u))).SampleLevel(_62, float2((_3862 == 0.0f) ? 0.0f : _3865, (_3864 == 0.0f) ? 0.0f : _3868), 0.0f);
                                float _3882 = _3880.x;
                                float _3883 = _3880.y;
                                float _3884 = _3880.z;
                                uint _3885 = (65535u & asuint(asfloat(heap_ByteAddressBuffer(_3536).Load<uint>((min(((_3533 < _3532) ? _3519 : _3533), 2147483584u) >> 2u) * 4 + 0)))) * 8u;
                                uint _3890 = asuint(asfloat(table_lists.Load<uint>((min((((_100 + 928u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3898 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3890, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3899 = _3885 + _3898;
                                uint _3902 = min(_3890, 999999u);
                                float _3908 = asfloat(heap_ByteAddressBuffer(_3902).Load<uint>((min(((_3899 < _3898) ? _3885 : _3899), 2147483584u) >> 2u) * 4 + 0));
                                uint _3941;
                                if (0.0f > _3908)
                                {
                                    uint _3911 = _3274 + 112u;
                                    uint _3917 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                    uint _3925 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3917, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _3926 = _3911 + _3925;
                                    uint _3929 = min(_3917, 999999u);
                                    _3941 = asuint(spvUnpackHalf2x16(asuint(asfloat(heap_ByteAddressBuffer(_3929).Load<uint>((min(((_3926 < _3925) ? _3911 : _3926), 2147483584u) >> 2u) * 4 + 0))) & 65535u).x);
                                }
                                else
                                {
                                    _3941 = asuint(_3908);
                                }
                                uint _3946 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                uint _3947 = 4u + _3946;
                                uint _3955 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3947 < _3946) ? 4u : _3947), 2147483584u) >> 2u) * 4 + 0)));
                                uint _3959 = 33554428u & (_3955 >> 7u);
                                uint _3961 = ((60u & (_3955 >> 3u)) << 8u) >> 8u;
                                uint _3963 = (_3961 * _3580) + _3959;
                                uint _3968 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                uint _3969 = _3963 + _3968;
                                uint _3982 = (_3961 * _3664) + _3959;
                                uint _3987 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                uint _3988 = _3982 + _3987;
                                uint _4001 = (_3961 * _3752) + _3959;
                                uint _4006 = asuint(asfloat(view_shifts.Load<uint>((_3554 >> 2u) * 4 + 0)));
                                uint _4007 = _4001 + _4006;
                                uint _4016 = _3274 + 60u;
                                uint _4021 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                uint _4029 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4021, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4030 = _4016 + _4029;
                                uint _4033 = min(_4021, 999999u);
                                uint _4044 = asuint(asfloat(heap_ByteAddressBuffer(_4033).Load<uint>((min(((_4030 < _4029) ? _4016 : _4030), 2147483584u) >> 2u) * 4 + 0))) << 5u;
                                uint _4048;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _4049 = _4044;
                                    uint _4057_dummy_parameter;
                                    uint _4058 = spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_4049 >> 5u), 606782u), 999999u))), 0u, _4057_dummy_parameter) - 1u;
                                    _4048 = ((_4058 << 30u) >> 30u) | (((_4058 >> 2u) & 16383u) << 2u);
                                }
                                uint _4086;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _4073 = _4044;
                                    uint _4080;
                                    spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_4073 >> 5u), 606782u), 999999u))), 0u, _4080);
                                    _4086 = ((2147487660u | ((_4080 - 1u) << 16u)) >> 12u) & 15u;
                                }
                                uint _4090 = (1u + ((_4048 << 16u) >> 16u)) >> (_4086 & 31u);
                                uint _4091 = _4090 & 7u;
                                uint _4093 = uint(asfloat(_3941));
                                float _4094 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3969 < _3968) ? _3963 : _3969), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                uint _4099 = _4090 >> ((8u - _4091) & 31u);
                                uint _4103 = ((_4093 >= _4099) ? (4294967295u + _4099) : _4093) * (256u >> (_4091 & 31u));
                                uint _4108 = min(min((_4044 >> 5u), 606782u), 999999u);
                                float4 _4111 = heap_Texture1D_float4(NonUniformResourceIndex(_4108)).Load(int2(_4103 + uint(_4094), 0u));
                                float _4115 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_3988 < _3987) ? _3982 : _3988), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float4 _4118 = heap_Texture1D_float4(NonUniformResourceIndex(_4108)).Load(int2(_4103 + uint(_4115), 0u));
                                float _4122 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_3550)).Load<uint>((min(((_4007 < _4006) ? _4001 : _4007), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float _4123 = _4118.y + _4111.y;
                                float _4124 = _4118.z + _4111.z;
                                float _4126 = _4118.x + _4111.x;
                                float4 _4128 = heap_Texture1D_float4(NonUniformResourceIndex(_4108)).Load(int2(_4103 + uint(_4122), 0u));
                                float _4132 = _4126 + _4128.x;
                                float _4133 = _4123 + _4128.y;
                                float _4134 = 0.3333333432674407958984375f * _3882;
                                float _4136 = (_3882 == 0.0f) ? 0.0f : _4134;
                                float _4137 = _4124 + _4128.z;
                                float _4138 = 0.3333333432674407958984375f * _3884;
                                float _4140 = (_3884 == 0.0f) ? 0.0f : _4138;
                                float _4141 = 0.3333333432674407958984375f * _3883;
                                float _4143 = (_3883 == 0.0f) ? 0.0f : _4141;
                                float _4144 = _4136 * _4132;
                                float _4150 = _4140 * _4137;
                                float _4156 = _4143 * _4133;
                                _6352 = asuint(((_4140 == 0.0f) || (_4137 == 0.0f)) ? 0.0f : _4150);
                                _6354 = asuint(((_4143 == 0.0f) || (_4133 == 0.0f)) ? 0.0f : _4156);
                                _6356 = asuint(((_4136 == 0.0f) || (_4132 == 0.0f)) ? 0.0f : _4144);
                            }
                            else
                            {
                                _6352 = 1065353216u;
                                _6354 = 1065353216u;
                                _6356 = 1065353216u;
                            }
                            _6353 = _6352;
                            _6355 = _6354;
                            _6357 = _6356;
                        }
                        else
                        {
                            _6353 = 1065353216u;
                            _6355 = 1065353216u;
                            _6357 = 1065353216u;
                        }
                        _4166 = _6353;
                        _4167 = _6355;
                        _4168 = _6357;
                        _4169 = 1176256512u;
                        _4170 = 0u;
                    }
                    else
                    {
                        _4166 = _3257;
                        _4167 = _3258;
                        _4168 = _2110;
                        _4169 = _3259;
                        _4170 = _3260;
                    }
                    uint _4198;
                    uint _4199;
                    uint _4200;
                    uint _4201;
                    uint _4202;
                    uint _4203;
                    if (_3264 || _3266)
                    {
                        _4198 = _4166;
                        _4199 = _4167;
                        _4200 = _2109;
                        _4201 = _4168;
                        _4202 = _4169;
                        _4203 = _4170;
                    }
                    else
                    {
                        uint _4176 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _4177 = min(_4176, 999999u);
                        uint _4186 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4176, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4187 = 1416u + _4186;
                        uint _4195 = asuint(asfloat(heap_ByteAddressBuffer(_4177).Load<uint>((min(((_4187 < _4186) ? 1416u : _4187), 2147483584u) >> 2u) * 4 + 0)));
                        _4198 = 0u;
                        _4199 = 0u;
                        _4200 = 0u;
                        _4201 = 0u;
                        _4202 = 0u;
                        _4203 = (_4195 * _4195) << 1u;
                    }
                    uint _4208 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                    uint _4209 = min(_4208, 999999u);
                    uint _4218 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4208, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _4219 = 1416u + _4218;
                    uint _4227 = asuint(asfloat(heap_ByteAddressBuffer(_4209).Load<uint>((min(((_4219 < _4218) ? 1416u : _4219), 2147483584u) >> 2u) * 4 + 0)));
                    float _4237 = (((1023680776u | _4199) & 2147483647u) == 0u) ? asfloat(1023680776u & _4199) : max(0.0322580635547637939453125f, asfloat(_4199));
                    float _4245 = (((1023680776u | _4201) & 2147483647u) == 0u) ? asfloat(1023680776u & _4201) : max(0.0322580635547637939453125f, asfloat(_4201));
                    float _4253 = (((1023680776u | _4198) & 2147483647u) == 0u) ? asfloat(1023680776u & _4198) : max(0.0322580635547637939453125f, asfloat(_4198));
                    float _4254 = 31.0f * _4237;
                    float _4258 = 31.0f * _4245;
                    float _4261 = 31.0f * _4253;
                    uint _4267 = (uint((_4237 == 0.0f) ? 0.0f : _4254) << 5u) | uint((_4245 == 0.0f) ? 0.0f : _4258);
                    uint _4282 = min(asuint(asfloat(table_lists.Load<uint>((min((((_99 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                    uint _4288 = 255u & _4267;
                    uint _4290 = (((_4227 * _338) * _4227) + _323) + (_4227 * _329);
                    uint _4297 = (_4290 << 2u) + (_4290 << 1u);
                    heap_RWBuffer_float4(_4282)[min(_4297, 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_4282)[min((1u | _4297), 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_4282)[min((2u + _4297), 134217727u)] = asfloat(_4288).xxxx;
                    heap_RWBuffer_float4(_4282)[min((3u + _4297), 134217727u)] = asfloat(128u | ((((uint((_4253 == 0.0f) ? 0.0f : _4261) << 10u) | _4267) >> 8u) & 127u)).xxxx;
                    heap_RWBuffer_float4(_4282)[min((4u + _4297), 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_4282)[min((5u + _4297), 134217727u)] = 0.0f.xxxx;
                    _4317 = _4288;
                    _4318 = _4200;
                    _4319 = 0u;
                    _4320 = _4202;
                    _4321 = _4203;
                }
                uint _5038;
                uint _5039;
                uint _5040;
                bool _6322;
                if (_3264 || _3265)
                {
                    _5038 = _4319;
                    _5039 = _4320;
                    _5040 = _4321;
                    _6322 = true;
                }
                else
                {
                    uint _4323 = 16383u & _4319;
                    uint _4324 = _4323 * 116u;
                    uint _4329 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                    uint _4337 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4329, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _4338 = _4324 + _4337;
                    uint _4341 = min(_4329, 999999u);
                    if (4290772992u > asuint(asfloat(heap_ByteAddressBuffer(_4341).Load<uint>((min(((_4338 < _4337) ? _4324 : _4338), 2147483584u) >> 2u) * 4 + 0))))
                    {
                        uint _4359 = asuint(asfloat(table_lists.Load<uint>((min((((_99 + 384u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4370 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4359, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4371 = _4323 * 4u;
                        uint _4372 = _4371 + _4370;
                        uint _4378;
                        heap_RWByteAddressBuffer(min(_4359, 999999u)).InterlockedAdd((min(((_4372 < _4370) ? _4371 : _4372), 2147483584u) >> 2u) * 4 + 0, 1u, _4378);
                    }
                    _66[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                    bool _4418 = (((((!(isnan(_476) || isnan(_476))) && (!(isnan(_478) || isnan(_478)))) && (!(isnan(_481) || isnan(_481)))) && (!(isnan(_759) || isnan(_759)))) && (!(isnan(_769) || isnan(_769)))) && (!(isnan(_726) || isnan(_726)));
                    if (_4418)
                    {
                        RayDesc _8ident = {float3(_476, _478, _481), 0.0f, float3(_759, _769, _726), 10000.0f};
                        // Site 3 (console entry 0x4070): structure view 1, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0xff; its candidate body runs in the Proceed() loop.
                        _4389.TraceRayInline(_53, 2u, 255u, _8ident);
                    }
                    uint _4423;
                    _4423 = 1176256512u;
                    uint _4424;
                    uint site3_count = 0u;
                    uint site3_cap = 0u;
                    for (;;)
                    {
                        bool _4426;
                        if (_4418)
                        {
                            bool _4425 = _4389.Proceed();
                            _4426 = _4425;
                        }
                        else
                        {
                            _4426 = false;
                        }
                        if (!(0u != uint(_4426)))
                        {
                            break;
                        }
                        // The title's stop (console 0x422c-0x4234): the count reaching 0xffffffff ends the walk with
                        // the cap flag all ones.
                        site3_count = site3_count + 1u;
                        if (site3_count == 4294967295u)
                        {
                            _4389.Abort();
                            site3_cap = 4294967295u;
                            break;
                        }
                        float _5023 = _4389.CandidateTriangleRayT();
                        bool _5024 = _4389.CandidateTriangleFrontFace();
                        uint _5026 = _5024 ? 254u : 255u;
                        uint _5029 = _4423 | asuint(_5023);
                        _4424 = (254u == _5026) ? asuint(((_5029 & 2147483647u) == 0u) ? asfloat(_5029) : min(asfloat(_4423), _5023)) : _4423;
                        if (_5026 != 254u)
                        {
                            _4389.CommitNonOpaqueTriangleHit();
                        }
                        _4423 = _4424;
                    }
                    uint _6348;
                    uint _6349;
                    uint _6350;
                    bool _6732;
                    {
                        bool _4432;
                        float _4433;
                        if (_4418)
                        {
                            uint _4429 = _4389.CommittedStatus();
                            float _4431 = _4389.CommittedRayT();
                            _4432 = _4429 == 1u;
                            _4433 = _4431;
                        }
                        else
                        {
                            _4432 = false;
                            _4433 = 0.0f;
                        }
                        uint _4435 = uint(_4432);
                        uint _4463;
                        // The walk's cap flag counts as a hit (0x47f8, 0x481c).
                        if (!((4294967295u == site3_cap) || (0u != ((0u != _4435) ? ((4u > (4u & _4435)) ? 1u : 2u) : 0u))))
                        {
                            _4463 = 0u;
                        }
                        else
                        {
                            float _4444 = asfloat(_2124);
                            float _4445 = asfloat(_4423);
                            bool _4446 = _4444 > _4445;
                            float _4447 = asfloat(_4432 ? asuint(_4433) : 1176256512u);
                            bool _4448 = _4444 < _4447;
                            bool _4450 = _4446 ? (!_4448) : true;
                            float _4451 = (-0.100000001490116119384765625f) + _4444;
                            bool _4458 = (_4447 < _4445) && (_4447 >= asfloat(_4450 ? asuint(_4451) : 0u));
                            _4463 = _4450 ? ((_4446 ? (_4448 ? false : _4458) : _4458) ? 4294967295u : 0u) : 4294967295u;
                        }
                        bool _4464 = 4294967295u == _4463;
                        uint _4948;
                        if (_4464)
                        {
                            _4948 = uint(_4464);
                        }
                        else
                        {
                            uint _4466 = _4324 + 4u;
                            uint _4471 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                            uint _4479 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4471, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _4480 = _4466 + _4479;
                            uint _4483 = min(_4471, 999999u);
                            uint _4945;
                            if (1u == (1u & (asuint(asfloat(heap_ByteAddressBuffer(_4483).Load<uint>((min(((_4480 < _4479) ? _4466 : _4480), 2147483584u) >> 2u) * 4 + 0))) >> 10u)))
                            {
                                uint _4497 = min((((_100 + 32u) >> 5u) << 2u), 2147483584u);
                                uint _4502 = asuint(asfloat(table_lists.Load<uint>((_4497 >> 2u) * 4 + 0)));
                                uint _4503 = min(_4502, 999999u);
                                uint _4512 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4502, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4521 = asuint(asfloat(table_lists.Load<uint>((min((((_99 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4522 = min(_4521, 999999u);
                                uint _4531 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4521, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4535 = ((32767u & _2102) * 64u) + 48u;
                                uint _4536 = _4535 + _4531;
                                uint _4546 = (asuint(asfloat(heap_ByteAddressBuffer(_4522).Load<uint>((min(((_4536 < _4531) ? _4535 : _4536), 2147483584u) >> 2u) * 4 + 0))) >> 10u) & 8191u;
                                uint _4548 = _4546 * 68u;
                                uint _4550 = _4548 + 20u;
                                uint _4551 = _4550 + _4512;
                                uint _4559 = asuint(asfloat(heap_ByteAddressBuffer(_4503).Load<uint>((min(((_4551 < _4512) ? _4550 : _4551), 2147483584u) >> 2u) * 4 + 0)));
                                uint _4560 = _4548 + 48u;
                                uint _4561 = _4560 + _4512;
                                uint _4569 = asuint(asfloat(heap_ByteAddressBuffer(_4503).Load<uint>((min(((_4561 < _4512) ? _4560 : _4561), 2147483584u) >> 2u) * 4 + 0)));
                                bool _4570 = int(4294967295u) < int(_4559);
                                bool _4571 = 0u != _4569;
                                uint _4913;
                                uint _4914;
                                if (_4570 ? (!_4571) : true)
                                {
                                    _4913 = _4569;
                                    _4914 = _4546;
                                }
                                else
                                {
                                    uint _4574 = _4324 + 12u;
                                    uint _4579 = asuint(asfloat(table_lists.Load<uint>((_107 >> 2u) * 4 + 0)));
                                    uint _4587 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4579, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4588 = _4574 + _4587;
                                    uint _4591 = min(_4579, 999999u);
                                    uint _4599 = _4324 + 16u;
                                    uint _4600 = _4599 + _4587;
                                    uint _4620 = min(((asuint(asfloat(heap_ByteAddressBuffer(_4591).Load<uint>((min(((_4588 < _4587) ? _4574 : _4588), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                    uint _4621 = min(_4620, 999999u);
                                    uint _4625 = min((min(_4620, 2097151u) << 2u), 2147483584u);
                                    uint _4632 = min(asuint(asfloat(view_shifts.Load<uint>((_4625 >> 2u) * 4 + 0))), 2147483584u) >> 2u;
                                    float2 _4639 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>(_4632 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>((_4632 + 1u) * 4 + 0)));
                                    uint _4646 = ((asuint(_4639.x) << 4u) & 2097136u) | 12u;
                                    uint _4648 = (_2101 << 2u) + _4646;
                                    uint _4653 = asuint(asfloat(view_shifts.Load<uint>((_4625 >> 2u) * 4 + 0)));
                                    uint _4654 = _4648 + _4653;
                                    uint _4662 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>((min(((_4654 < _4653) ? _4648 : _4654), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4669 = asuint(asfloat(view_shifts.Load<uint>((_4625 >> 2u) * 4 + 0)));
                                    uint _4670 = 12u + (32752u & (_4662 >> 17u));
                                    uint _4671 = _4670 + _4669;
                                    uint _4675 = min(((_4671 < _4669) ? _4670 : _4671), 2147483584u) >> 2u;
                                    float2 _4682 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>(_4675 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>((_4675 + 1u) * 4 + 0)));
                                    uint _4697 = (((asuint(_4639.y) << 2u) + _4646) + (254u & (_4662 << 1u))) + ((((asuint(_4682.x) << 2u) & 65536u) | (65535u & asuint(_4682.y))) << 1u);
                                    uint _4698 = 2147483644u & _4697;
                                    uint _4703 = asuint(asfloat(view_shifts.Load<uint>((_4625 >> 2u) * 4 + 0)));
                                    uint _4704 = _4698 + _4703;
                                    uint _4712 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4621)).Load<uint>((min(((_4704 < _4703) ? _4698 : _4704), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4714 = (_4559 * 48u) + 12u;
                                    uint _4719 = asuint(asfloat(table_lists.Load<uint>((_149 >> 2u) * 4 + 0)));
                                    uint _4727 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4719, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4728 = _4714 + _4727;
                                    uint _4731 = min(_4719, 999999u);
                                    uint _4751 = min(((asuint(asfloat(heap_ByteAddressBuffer(_4591).Load<uint>((min(((_4600 < _4587) ? _4599 : _4600), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                    uint _4752 = min(_4751, 999999u);
                                    uint _4756 = min((min(_4751, 2097151u) << 2u), 2147483584u);
                                    uint _4761 = asuint(asfloat(view_shifts.Load<uint>((_4756 >> 2u) * 4 + 0)));
                                    uint _4762 = 4u + _4761;
                                    uint _4770 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4752)).Load<uint>((min(((_4762 < _4761) ? 4u : _4762), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4780 = ((((60u & (_4770 >> 3u)) << 8u) >> 8u) * ((((_4570 && (_4571 && (1u == (1u & (_4697 >> 1u))))) ? (_4712 >> 16u) : (65535u & _4712)) << 8u) >> 8u)) + (33554428u & (_4770 >> 7u));
                                    uint _4785 = asuint(asfloat(view_shifts.Load<uint>((_4756 >> 2u) * 4 + 0)));
                                    uint _4786 = _4780 + _4785;
                                    uint _4801 = min(((_4569 << 5u) >> 5u), 606782u);
                                    uint _4802 = min(_4801, 999999u);
                                    uint _4806 = min((min(_4801, 2097151u) << 2u), 2147483584u);
                                    uint _4811 = asuint(asfloat(view_shifts.Load<uint>((_4806 >> 2u) * 4 + 0)));
                                    uint _4817 = uint(float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4752)).Load<uint>((min(((_4786 < _4785) ? _4780 : _4786), 2147483584u) >> 2u) * 4 + 0))) >> 24u) & 255u)) * asuint(asfloat(view_strides.Load<uint>((_4806 >> 2u) * 4 + 0)));
                                    uint _4818 = _4817 + _4811;
                                    uint _4826 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4802)).Load<uint>((min(((_4818 < _4811) ? _4817 : _4818), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4828 = ((asuint(asfloat(heap_ByteAddressBuffer(_4731).Load<uint>((min(((_4728 < _4727) ? _4714 : _4728), 2147483584u) >> 2u) * 4 + 0))) >> 16u) * 32u) + 24u;
                                    uint _4833 = asuint(asfloat(table_lists.Load<uint>((min((((_100 + 192u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4841 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4833, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4842 = _4828 + _4841;
                                    uint _4845 = min(_4833, 999999u);
                                    uint _4862 = asuint(asfloat(view_shifts.Load<uint>((_4806 >> 2u) * 4 + 0)));
                                    uint _4868 = 256u * asuint(asfloat(view_strides.Load<uint>((_4806 >> 2u) * 4 + 0)));
                                    uint _4869 = _4868 + _4862;
                                    uint _4881 = ((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_4802)).Load<uint>((min(((_4869 < _4862) ? _4868 : _4869), 2147483584u) >> 2u) * 4 + 0))) + ((_4570 && (_4571 && (256u > _4826))) ? _4826 : 0u)) * 100u) + 48u;
                                    uint _4886 = asuint(asfloat(table_lists.Load<uint>((min((((_100 + 1088u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4894 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4886, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4895 = _4881 + _4894;
                                    uint _4898 = min(_4886, 999999u);
                                    _4913 = (_4570 && (_4571 && (1u == (1u & ((asuint(asfloat(heap_ByteAddressBuffer(_4845).Load<uint>((min(((_4842 < _4841) ? _4828 : _4842), 2147483584u) >> 2u) * 4 + 0))) >> 17u) & (asuint(asfloat(heap_ByteAddressBuffer(_4898).Load<uint>((min(((_4895 < _4894) ? _4881 : _4895), 2147483584u) >> 2u) * 4 + 0))) >> 3u)))))) ? 4294967295u : 0u;
                                    _4914 = 256u;
                                }
                                uint _6351;
                                if (_4570 && _4571)
                                {
                                    _6351 = _4913;
                                }
                                else
                                {
                                    uint _4917 = (_4914 * 68u) + 8u;
                                    uint _4922 = asuint(asfloat(table_lists.Load<uint>((_4497 >> 2u) * 4 + 0)));
                                    uint _4930 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4922, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _4931 = _4917 + _4930;
                                    uint _4934 = min(_4922, 999999u);
                                    bool _4941 = 0.0f < asfloat(heap_ByteAddressBuffer(_4934).Load<uint>((min(((_4931 < _4930) ? _4917 : _4931), 2147483584u) >> 2u) * 4 + 0));
                                    _6351 = (_4570 ? (_4571 ? false : _4941) : _4941) ? 4294967295u : 0u;
                                }
                                _4945 = _6351;
                            }
                            else
                            {
                                _4945 = 0u;
                            }
                            _4948 = uint(4294967295u == _4945);
                        }
                        uint _4977;
                        if (0u != _4948)
                        {
                            uint _4958 = asuint(asfloat(table_lists.Load<uint>((min((((_99 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _4968 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4958, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _4969 = _338 * 4u;
                            uint _4970 = _4969 + _4968;
                            uint _4976;
                            heap_RWByteAddressBuffer(min(_4958, 999999u)).InterlockedAdd((min(((_4970 < _4968) ? _4969 : _4970), 2147483584u) >> 2u) * 4 + 0, 1u, _4976);
                            _4977 = _4948;
                        }
                        else
                        {
                            _4977 = 0u;
                        }
                        uint _4982 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _4983 = min(_4982, 999999u);
                        uint _4992 = asuint(asfloat(view_shifts.Load<uint>((min((min(_4982, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _4993 = 1416u + _4992;
                        uint _5001 = asuint(asfloat(heap_ByteAddressBuffer(_4983).Load<uint>((min(((_4993 < _4992) ? 1416u : _4993), 2147483584u) >> 2u) * 4 + 0)));
                        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_99 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min((((_5001 * _329) + _323) + ((_5001 * _338) * _5001)), 134217727u)] = asfloat(_4317).xxxx;
                        _6348 = _4977;
                        _6349 = _2124;
                        _6350 = 1u;
                        _6732 = true;
                    }
                    _5038 = _6348;
                    _5039 = _6349;
                    _5040 = _6350;
                    _6322 = _6732;
                }
                if (_6322)
                {
                    uint _5041 = WaveActiveSum(_5040);
                    if (!((_5041 != 0u) ? (!(firstbitlow(WaveActiveBallot(true).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))) : true))
                    {
                        uint _5065 = asuint(asfloat(table_lists.Load<uint>((min((((_99 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5075 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5065, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5076 = _338 * 4u;
                        uint _5077 = _5076 + _5075;
                        uint _5083;
                        heap_RWByteAddressBuffer(min(_5065, 999999u)).InterlockedAdd((min(((_5077 < _5075) ? _5076 : _5077), 2147483584u) >> 2u) * 4 + 0, _5041, _5083);
                    }
                    uint _5088 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                    uint _5089 = min(_5088, 999999u);
                    uint _5098 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5088, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _5099 = 1416u + _5098;
                    uint _5107 = asuint(asfloat(heap_ByteAddressBuffer(_5089).Load<uint>((min(((_5099 < _5098) ? 1416u : _5099), 2147483584u) >> 2u) * 4 + 0)));
                    uint _5108 = _5107 + 2u;
                    uint _5109 = _5108 * (_338 & 127u);
                    uint _5110 = _5108 * (_338 >> 7u);
                    uint _5111 = _5109 + 1u;
                    uint _5112 = _5110 + 1u;
                    float _5115 = asfloat(_5039);
                    heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5111 + _323, _5112 + _329)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                    if (0u == _323)
                    {
                        uint _5128 = _5107 + _5112;
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5109, (~_329) + _5128)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        if (0u == _329)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5107 + _5111, _5128)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        }
                        if ((_5107 + 4294967295u) == _329)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5107 + _5111, _5110)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    bool _5166 = 0u == _329;
                    if (_5166)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2((~_323) + (_5107 + _5111), _5110)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                    }
                    uint _5180 = _5107 + 4294967295u;
                    if (_5180 == _323)
                    {
                        uint _5182 = _5107 + _5112;
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5107 + _5111, (~_329) + _5182)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        if (_5180 == _329)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5109, _5110)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        }
                        if (_5166)
                        {
                            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2(_5109, _5182)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                        }
                    }
                    if (_5180 == _329)
                    {
                        heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_530 >> 2u) * 4 + 0))), 999999u))[uint2((~_323) + (_5107 + _5111), _5107 + _5112)] = float4(_5115, 0.0f, 0.0f, 0.0f);
                    }
                    bool _5232 = 0u != _2125;
                    bool _5233 = 0u != _4318;
                    uint _5779;
                    bool _6326;
                    if (_5232 ? (!_5233) : true)
                    {
                        _5779 = _479;
                        _6326 = true;
                    }
                    else
                    {
                        uint _5240 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                        uint _5241 = min(_5240, 999999u);
                        uint _5250 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5240, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _5251 = 1588u + _5250;
                        uint _5259 = 1592u + _5250;
                        uint _5267 = 1596u + _5250;
                        uint _5275 = 1600u + _5250;
                        float _5282 = asfloat(heap_ByteAddressBuffer(_5241).Load<uint>((min(((_5275 < _5250) ? 1600u : _5275), 2147483584u) >> 2u) * 4 + 0));
                        uint _5283 = 1680u + _5250;
                        float _5291 = asfloat(_2124);
                        float _5295 = mad(-0.25f, _759, mad(_5291, _759, _476));
                        float _5296 = mad(-0.25f, _769, mad(_5291, _769, _478));
                        float _5298 = mad(-0.25f, _726, mad(_5291, _726, _481));
                        uint _5300 = asuint(mad(_5282, _5295, asfloat(heap_ByteAddressBuffer(_5241).Load<uint>((min(((_5251 < _5250) ? 1588u : _5251), 2147483584u) >> 2u) * 4 + 0))));
                        uint _5302 = asuint(mad(_5282, _5296, asfloat(heap_ByteAddressBuffer(_5241).Load<uint>((min(((_5259 < _5250) ? 1592u : _5259), 2147483584u) >> 2u) * 4 + 0))));
                        uint _5304 = asuint(mad(asfloat(heap_ByteAddressBuffer(_5241).Load<uint>((min(((_5283 < _5250) ? 1680u : _5283), 2147483584u) >> 2u) * 4 + 0)), _5298, asfloat(heap_ByteAddressBuffer(_5241).Load<uint>((min(((_5267 < _5250) ? 1596u : _5267), 2147483584u) >> 2u) * 4 + 0))));
                        uint _5307;
                        _5307 = 0u;
                        bool _6328;
                        uint _5305 = 0u;
                        uint _5309 = _5304;
                        uint _5311 = _5302;
                        uint _5313 = _5300;
                        float _5315;
                        float _5318;
                        float _5321;
                        uint _5324;
                        uint _5325;
                        uint _5326;
                        bool _5329;
                        for (;;)
                        {
                            _5315 = asfloat(_5313);
                            _5318 = asfloat(_5311);
                            _5321 = asfloat(_5309);
                            _5324 = 2147483647u & _5313;
                            _5325 = 2147483647u & _5311;
                            _5326 = 2147483647u & _5309;
                            _5329 = (abs(_5315) >= 1.0f) ? false : ((abs(_5318) >= 1.0f) ? false : (!(abs(_5321) >= 1.0f)));
                            uint _5357;
                            if (_5329)
                            {
                                _5357 = 0u;
                            }
                            else
                            {
                                uint _5334 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                uint _5335 = min(_5334, 999999u);
                                uint _5344 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5334, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _5345 = 1840u + _5344;
                                _5357 = ((asuint(asfloat(heap_ByteAddressBuffer(_5335).Load<uint>((min(((_5345 < _5344) ? 1840u : _5345), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _5307) ? 4294967295u : 0u;
                            }
                            if (4294967295u == _5357)
                            {
                                uint _5308 = _5307 + 1u;
                                uint _5714 = _5308 << 4u;
                                uint _5715 = _5714 + 1588u;
                                uint _5716 = _5714 + 1680u;
                                uint _5721 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                uint _5722 = min(_5721, 999999u);
                                uint _5731 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5721, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _5732 = _5715 + _5731;
                                uint _5740 = _5715 + 4u;
                                uint _5741 = _5740 + _5731;
                                uint _5749 = _5715 + 8u;
                                uint _5750 = _5749 + _5731;
                                uint _5758 = _5715 + 12u;
                                uint _5759 = _5758 + _5731;
                                float _5766 = asfloat(heap_ByteAddressBuffer(_5722).Load<uint>((min(((_5759 < _5731) ? _5758 : _5759), 2147483584u) >> 2u) * 4 + 0));
                                uint _5767 = _5716 + _5731;
                                uint _5306 = _5305 + 1u;
                                if (_5306 < 4096u)
                                {
                                    _5305 = _5306;
                                    _5307 = _5308;
                                    _5309 = asuint(mad(asfloat(heap_ByteAddressBuffer(_5722).Load<uint>((min(((_5767 < _5731) ? _5716 : _5767), 2147483584u) >> 2u) * 4 + 0)), _5298, asfloat(heap_ByteAddressBuffer(_5722).Load<uint>((min(((_5750 < _5731) ? _5749 : _5750), 2147483584u) >> 2u) * 4 + 0))));
                                    _5311 = asuint(mad(_5766, _5296, asfloat(heap_ByteAddressBuffer(_5722).Load<uint>((min(((_5741 < _5731) ? _5740 : _5741), 2147483584u) >> 2u) * 4 + 0))));
                                    _5313 = asuint(mad(_5766, _5295, asfloat(heap_ByteAddressBuffer(_5722).Load<uint>((min(((_5732 < _5731) ? _5715 : _5732), 2147483584u) >> 2u) * 4 + 0))));
                                    continue;
                                }
                                else
                                {
                                    _6328 = false;
                                    break;
                                }
                            }
                            else
                            {
                                _6328 = true;
                                break;
                            }
                        }
                        uint _6331;
                        bool _6735;
                        if (_6328)
                        {
                            uint _6330;
                            if ((1.0f < asfloat(_5324)) || ((1.0f < asfloat(_5325)) || (1.0f < asfloat(_5326))))
                            {
                                _6330 = asuint(_5296);
                            }
                            else
                            {
                                uint _5371 = asuint(asfloat(table_lists.Load<uint>((_113 >> 2u) * 4 + 0)));
                                uint _5372 = min(_5371, 999999u);
                                uint _5381 = asuint(asfloat(view_shifts.Load<uint>((min((min(_5371, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _5382 = 1420u + _5381;
                                uint _5390 = asuint(asfloat(heap_ByteAddressBuffer(_5372).Load<uint>((min(((_5382 < _5381) ? 1420u : _5382), 2147483584u) >> 2u) * 4 + 0)));
                                uint _5391 = 1424u + _5381;
                                uint _5399 = asuint(asfloat(heap_ByteAddressBuffer(_5372).Load<uint>((min(((_5391 < _5381) ? 1424u : _5391), 2147483584u) >> 2u) * 4 + 0)));
                                float _5400 = mad(_5321, 0.5f, 0.5f);
                                float _5401 = mad(_5315, 0.5f, 0.5f);
                                float _5402 = float(_5399);
                                float _5403 = float(_5390);
                                float _5405 = _5402 * _5400;
                                float _5409 = ((_5402 == 0.0f) || (_5400 == 0.0f)) ? 0.0f : _5405;
                                float _5410 = mad(_5318, 0.5f, 0.5f);
                                uint _5412 = uint(int(mad(_5402, _5400, -0.5f)));
                                float _5414 = _5403 * _5410;
                                bool _5415 = _5403 == 0.0f;
                                float _5418 = (_5415 || (_5410 == 0.0f)) ? 0.0f : _5414;
                                uint _5419 = uint(int(mad(_5403, _5401, -0.5f)));
                                float _5420 = _5403 * _5401;
                                float _5423 = (_5415 || (_5401 == 0.0f)) ? 0.0f : _5420;
                                uint _5424 = uint(int(mad(_5403, _5410, -0.5f)));
                                uint _5630;
                                uint _5430;
                                uint _5432;
                                uint _5434;
                                uint _5436;
                                uint _5425 = 0u;
                                uint _5427 = 0u;
                                uint _5429 = 4294967295u;
                                uint _5431 = 4294967295u;
                                uint _5433 = 4294967295u;
                                uint _5435 = 0u;
                                bool _5438;
                                uint _5439;
                                bool _5440;
                                bool _5441;
                                bool _5443;
                                for (;;)
                                {
                                    _5438 = _5390 <= _5424;
                                    _5439 = (_5427 >> 2u) + _5419;
                                    _5440 = _5399 <= _5412;
                                    _5441 = _5390 <= _5439;
                                    _5443 = _5438 || (_5440 || _5441);
                                    uint _5499;
                                    uint _5500;
                                    uint _5501;
                                    uint _5502;
                                    if (_5443)
                                    {
                                        _5499 = _5429;
                                        _5500 = _5431;
                                        _5501 = _5433;
                                        _5502 = _5435;
                                    }
                                    else
                                    {
                                        uint _6344;
                                        uint _6345;
                                        uint _6346;
                                        uint _6347;
                                        if (int(4294967295u) < int((_5412 | _5439) | _5424))
                                        {
                                            float _5448 = 0.5f - _5418;
                                            float _5450 = 0.5f - _5423;
                                            float _5451 = 0.5f - _5409;
                                            float _5452 = _5448 + float(int(_5424));
                                            float _5454 = _5450 + float(int(_5439));
                                            float _5455 = _5452 * _5452;
                                            bool _5456 = _5452 == 0.0f;
                                            float _5458 = _5451 + float(int(_5412));
                                            float _5461 = rsqrt(mad(_5458, _5458, mad(_5454, _5454, _5456 ? 0.0f : _5455)));
                                            float _5462 = _5461 * _5452;
                                            bool _5463 = _5461 == 0.0f;
                                            float _5465 = (_5463 || _5456) ? 0.0f : _5462;
                                            float _5466 = _5461 * _5454;
                                            float _5470 = _5461 * _5458;
                                            float _5474 = (-0.0f) - _769;
                                            float _5475 = _5474 * _5465;
                                            float _5480 = (-0.0f) - _759;
                                            float _5482 = (-0.0f) - _726;
                                            float _5484 = clamp(mad((_5463 || (_5458 == 0.0f)) ? 0.0f : _5470, _5482, mad(_5480, (_5463 || (_5454 == 0.0f)) ? 0.0f : _5466, ((_5474 == 0.0f) || (_5465 == 0.0f)) ? 0.0f : _5475)), 0.0f, 1.0f);
                                            uint _5485 = asuint(_5484);
                                            float _5486 = asfloat(_5435);
                                            bool _5487 = _5484 > _5486;
                                            _6344 = _5487 ? _5412 : _5429;
                                            _6345 = _5487 ? _5424 : _5431;
                                            _6346 = _5487 ? _5439 : _5433;
                                            _6347 = asuint((((_5485 | _5435) & 2147483647u) == 0u) ? asfloat(_5485 & _5435) : max(_5484, _5486));
                                        }
                                        else
                                        {
                                            _6344 = _5429;
                                            _6345 = _5431;
                                            _6346 = _5433;
                                            _6347 = _5435;
                                        }
                                        _5499 = _6344;
                                        _5500 = _6345;
                                        _5501 = _6346;
                                        _5502 = _6347;
                                    }
                                    uint _5503 = 1u + _5412;
                                    bool _5504 = _5399 <= _5503;
                                    uint _5562;
                                    uint _5563;
                                    uint _5564;
                                    uint _5565;
                                    if (_5438 || (_5441 || _5504))
                                    {
                                        _5562 = _5499;
                                        _5563 = _5500;
                                        _5564 = _5501;
                                        _5565 = _5502;
                                    }
                                    else
                                    {
                                        uint _6340;
                                        uint _6341;
                                        uint _6342;
                                        uint _6343;
                                        if (int(4294967295u) < int((_5503 | _5439) | _5424))
                                        {
                                            float _5511 = 0.5f - _5418;
                                            float _5513 = 0.5f - _5423;
                                            float _5514 = 0.5f - _5409;
                                            float _5515 = _5511 + float(int(_5424));
                                            float _5517 = _5513 + float(int(_5439));
                                            float _5518 = _5515 * _5515;
                                            bool _5519 = _5515 == 0.0f;
                                            float _5521 = _5514 + float(int(_5503));
                                            float _5524 = rsqrt(mad(_5521, _5521, mad(_5517, _5517, _5519 ? 0.0f : _5518)));
                                            float _5525 = _5524 * _5515;
                                            bool _5526 = _5524 == 0.0f;
                                            float _5528 = (_5526 || _5519) ? 0.0f : _5525;
                                            float _5529 = _5524 * _5517;
                                            float _5533 = _5524 * _5521;
                                            float _5537 = (-0.0f) - _769;
                                            float _5538 = _5537 * _5528;
                                            float _5543 = (-0.0f) - _759;
                                            float _5545 = (-0.0f) - _726;
                                            float _5547 = clamp(mad((_5526 || (_5521 == 0.0f)) ? 0.0f : _5533, _5545, mad(_5543, (_5526 || (_5517 == 0.0f)) ? 0.0f : _5529, ((_5537 == 0.0f) || (_5528 == 0.0f)) ? 0.0f : _5538)), 0.0f, 1.0f);
                                            uint _5548 = asuint(_5547);
                                            float _5549 = asfloat(_5502);
                                            bool _5550 = _5547 > _5549;
                                            _6340 = _5550 ? _5503 : _5499;
                                            _6341 = _5550 ? _5424 : _5500;
                                            _6342 = _5550 ? _5439 : _5501;
                                            _6343 = asuint((((_5548 | _5502) & 2147483647u) == 0u) ? asfloat(_5548 & _5502) : max(_5547, _5549));
                                        }
                                        else
                                        {
                                            _6340 = _5499;
                                            _6341 = _5500;
                                            _6342 = _5501;
                                            _6343 = _5502;
                                        }
                                        _5562 = _6340;
                                        _5563 = _6341;
                                        _5564 = _6342;
                                        _5565 = _6343;
                                    }
                                    uint _5566 = 1u + _5424;
                                    bool _5568 = _5390 <= _5566;
                                    uint _5626;
                                    uint _5627;
                                    uint _5628;
                                    uint _5629;
                                    if (_5440 || (_5441 || _5568))
                                    {
                                        _5626 = _5562;
                                        _5627 = _5563;
                                        _5628 = _5564;
                                        _5629 = _5565;
                                    }
                                    else
                                    {
                                        uint _6336;
                                        uint _6337;
                                        uint _6338;
                                        uint _6339;
                                        if (int(4294967295u) < int((_5412 | _5439) | _5566))
                                        {
                                            float _5575 = 0.5f - _5418;
                                            float _5577 = 0.5f - _5423;
                                            float _5578 = 0.5f - _5409;
                                            float _5579 = _5575 + float(int(_5566));
                                            float _5581 = _5577 + float(int(_5439));
                                            float _5582 = _5579 * _5579;
                                            bool _5583 = _5579 == 0.0f;
                                            float _5585 = _5578 + float(int(_5412));
                                            float _5588 = rsqrt(mad(_5585, _5585, mad(_5581, _5581, _5583 ? 0.0f : _5582)));
                                            float _5589 = _5588 * _5579;
                                            bool _5590 = _5588 == 0.0f;
                                            float _5592 = (_5590 || _5583) ? 0.0f : _5589;
                                            float _5593 = _5588 * _5581;
                                            float _5597 = _5588 * _5585;
                                            float _5601 = (-0.0f) - _769;
                                            float _5602 = _5601 * _5592;
                                            float _5607 = (-0.0f) - _759;
                                            float _5609 = (-0.0f) - _726;
                                            float _5611 = clamp(mad((_5590 || (_5585 == 0.0f)) ? 0.0f : _5597, _5609, mad(_5607, (_5590 || (_5581 == 0.0f)) ? 0.0f : _5593, ((_5601 == 0.0f) || (_5592 == 0.0f)) ? 0.0f : _5602)), 0.0f, 1.0f);
                                            uint _5612 = asuint(_5611);
                                            float _5613 = asfloat(_5565);
                                            bool _5614 = _5611 > _5613;
                                            _6336 = _5614 ? _5412 : _5562;
                                            _6337 = _5614 ? _5566 : _5563;
                                            _6338 = _5614 ? _5439 : _5564;
                                            _6339 = asuint((((_5612 | _5565) & 2147483647u) == 0u) ? asfloat(_5612 & _5565) : max(_5611, _5613));
                                        }
                                        else
                                        {
                                            _6336 = _5562;
                                            _6337 = _5563;
                                            _6338 = _5564;
                                            _6339 = _5565;
                                        }
                                        _5626 = _6336;
                                        _5627 = _6337;
                                        _5628 = _6338;
                                        _5629 = _6339;
                                    }
                                    _5630 = (_5427 + 1u) + 1u;
                                    if (_5441 || (_5504 || _5568))
                                    {
                                        _5430 = _5626;
                                        _5432 = _5627;
                                        _5434 = _5628;
                                        _5436 = _5629;
                                    }
                                    else
                                    {
                                        uint _6332;
                                        uint _6333;
                                        uint _6334;
                                        uint _6335;
                                        if (int(4294967295u) < int((_5503 | _5439) | _5566))
                                        {
                                            float _5637 = 0.5f - _5418;
                                            float _5639 = 0.5f - _5423;
                                            float _5640 = 0.5f - _5409;
                                            float _5641 = _5637 + float(int(_5566));
                                            float _5643 = _5639 + float(int(_5439));
                                            float _5644 = _5641 * _5641;
                                            bool _5645 = _5641 == 0.0f;
                                            float _5647 = _5640 + float(int(_5503));
                                            float _5650 = rsqrt(mad(_5647, _5647, mad(_5643, _5643, _5645 ? 0.0f : _5644)));
                                            float _5651 = _5650 * _5641;
                                            bool _5652 = _5650 == 0.0f;
                                            float _5654 = (_5652 || _5645) ? 0.0f : _5651;
                                            float _5655 = _5650 * _5643;
                                            float _5659 = _5650 * _5647;
                                            float _5663 = (-0.0f) - _769;
                                            float _5664 = _5663 * _5654;
                                            float _5669 = (-0.0f) - _759;
                                            float _5671 = (-0.0f) - _726;
                                            float _5673 = clamp(mad((_5652 || (_5647 == 0.0f)) ? 0.0f : _5659, _5671, mad(_5669, (_5652 || (_5643 == 0.0f)) ? 0.0f : _5655, ((_5663 == 0.0f) || (_5654 == 0.0f)) ? 0.0f : _5664)), 0.0f, 1.0f);
                                            uint _5674 = asuint(_5673);
                                            float _5675 = asfloat(_5629);
                                            bool _5676 = _5673 > _5675;
                                            _6332 = _5676 ? _5503 : _5626;
                                            _6333 = _5676 ? _5566 : _5627;
                                            _6334 = _5676 ? _5439 : _5628;
                                            _6335 = asuint((((_5674 | _5629) & 2147483647u) == 0u) ? asfloat(_5674 & _5629) : max(_5673, _5675));
                                        }
                                        else
                                        {
                                            _6332 = _5626;
                                            _6333 = _5627;
                                            _6334 = _5628;
                                            _6335 = _5629;
                                        }
                                        _5430 = _6332;
                                        _5432 = _6333;
                                        _5434 = _6334;
                                        _5436 = _6335;
                                    }
                                    uint _5428 = (_5630 + 1u) + 1u;
                                    uint _5426 = _5425 + 1u;
                                    if ((_5428 == 8u) || (_5426 >= 4096u))
                                    {
                                        break;
                                    }
                                    else
                                    {
                                        _5425 = _5426;
                                        _5427 = _5428;
                                        _5429 = _5430;
                                        _5431 = _5432;
                                        _5433 = _5434;
                                        _5435 = _5436;
                                        continue;
                                    }
                                }
                                uint _6329;
                                if (4294967295u != _5434)
                                {
                                    uint _5703 = ((_5430 + (((_5390 * uint(float(_5307))) * _5390) * _5399)) + (_5399 * _5432)) + ((_5399 * _5434) * _5390);
                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_510 >> 2u) * 4 + 0))), 999999u))[min(_5703, 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                    _6329 = _5703;
                                }
                                else
                                {
                                    _6329 = _5432;
                                }
                                _6330 = _6329;
                            }
                            _6331 = _6330;
                            _6735 = true;
                        }
                        else
                        {
                            _6331 = _564;
                            _6735 = false;
                        }
                        _5779 = _6331;
                        _6326 = _6735;
                    }
                    if (_6326)
                    {
                        float _5781 = asfloat(_2104);
                        float _5782 = 2047.0f * _5781;
                        uint _5791 = _2124 & 2147483647u;
                        uint _5792 = _5791 - 939524096u;
                        uint _5799 = ((_5792 + 4095u) + ((_5792 >> 13u) & 1u)) >> 13u;
                        uint _5806 = _5791 >> 23u;
                        uint _5807 = 126u - _5806;
                        uint _5810 = (_5807 > 31u) ? 31u : _5807;
                        uint _5815 = (_5806 == 0u) ? 0u : ((_5791 & 8388607u) | 8388608u);
                        uint _5816 = _5815 >> _5810;
                        uint _5817 = _5810 - 1u;
                        float _5843 = asfloat(_2103);
                        float _5844 = 2047.0f * _5843;
                        uint _5863 = ((_5107 * _329) + _323) + ((_5107 * _338) * _5107);
                        uint _5878 = (_5863 << 1u) + _5863;
                        uint _5890 = min(asuint(asfloat(table_lists.Load<uint>((min((((_99 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                        heap_RWBuffer_float4(_5890)[min(_5878, 134217727u)] = asfloat((((_2097 << 27u) | ((0u != _2098) ? 32768u : 0u)) | (uint((_5843 == 0.0f) ? 0.0f : _5844) << 16u)) | (32767u & ((_5779 & 4294901760u) | ((((_5791 > 2139095040u) ? (((_5791 >> 13u) & 1023u) | 32256u) : ((_5791 < 947912704u) ? (_5816 + (((_5815 >> _5817) & 1u) & (uint((_5815 & ((1u << _5817) - 1u)) != 0u) | (_5816 & 1u)))) : ((_5791 == 2139095040u) ? 31744u : ((_5799 >= 31744u) ? 31744u : _5799)))) | ((_2124 >> 16u) & 32768u)) & 65535u)))).xxxx;
                        heap_RWBuffer_float4(_5890)[min((1u + _5878), 134217727u)] = asfloat(((_2102 << 17u) | (130048u & (_2099 << 10u))) | (1023u & _2100)).xxxx;
                        heap_RWBuffer_float4(_5890)[min((2u + _5878), 134217727u)] = asfloat((((uint((_5781 == 0.0f) ? 0.0f : _5782) | (_5232 ? 2147483648u : 0u)) | (268433408u & (_2101 << 11u))) | ((0u != _5038) ? 268435456u : 0u)) | (_5233 ? 1073741824u : 0u)).xxxx;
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
