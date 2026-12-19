// be59cd593738e557, compute: PPR_Raytrace.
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
// be59cd593738e557.compute.views (view 0 at t248 space1, table at root parameter 1 dword 0; view 1 at t249
// space1, table at root parameter 1 dword 8). Every name is a number of the decompile. Each TraceRayInline
// is marked with its site.
//
// Each candidate loop (the loop over a query's Proceed()) stops where the console's walk stops, in place of the
// translator's bound on it (4096 passes, whose trip ended the program): it counts in its site's count, 0 at the
// trace and +1 for each candidate before its body, makes the console walk's test of its count, and where the test
// ends the walk it ends the query (Abort()) with the committed state as it stands and leaves. The code after X gets
// what the console's walk leaves it, where the translation gave it 0 (emit/sites.rs, Meaning::Zero): the cap flag,
// all ones at the cap and else 0, and the count. A pass of the console's walk is a node visit and a pass of the
// loop a candidate, and a ray has at most as many candidates as node visits: the host's stop never ends a ray the
// console would not have ended, and it may let one go on that the console would have ended. Per site:
// - The cap is dword +0x78 of the buffer at table +0x160 (console 0x940, s66), a title constant: walk_cap, read as
//   the translation reads it after sites 2 and 3.
// - Site 1: the count reaching the cap ends the walk (0xd54 counts, 0xd5c compares, s66 <= count) with the cap flag
//   v37 (site1_cap) all ones (0xd7c). The code after X takes the flag as a hit whose result is the cap's: index
//   0x3ff with no structure read, t -1.0 (0x1470-0x1544).
// - Sites 2 and 3: the walk goes on while the count is below the cap (2: 0x1728 counts, 0x18ec compares; 3: 0x2108,
//   0x22cc), from 0 again at site 3 (0x20e4). The count v21 (site23_count) is compared with the cap after the pair
//   (0x29dc): at the cap, a hit whose result is the cap's (0x29f4-0x2ab4).
//
// The reading of the sites:
//
// # Query sites: be59cd593738e557 (PPR_Raytrace) [V unless marked]
// Offsets are the console program's. Branch targets are offset + 4 + 4 · simm16. Wave32, 64-bit form,
// three node tests, three sites, each with a candidate body; sites 2 and 3 are a pair. No handled sibling. Per pixel
// one reflection ray [I] from the pixel's position moved 1e-4 along the direction (0xae4-0xaf4), t max from a cascade
// lookup, 10000 when negative (0x970-0x974).
//
// ## Views
// - Table at s[6:7], +0x00: `s_load_dwordx4 s[60:63]` at 0x948; sites 1 and 3 (s10 = s60 & ~0xff, s63 = s61 & 0xff).
// - Table at s[6:7], +0x20: `s_load_dwordx4 s[0:3]` at 0x163c; site 2 (s10, s65).
// - Which site runs: v16 = |a point - the position| [I] against |s67| (CB +0x7c8 of slot 0 +0x380; 0x9e0). Farther:
//   site 1. Else site 2, then site 3 on the lanes site 2 committed nothing (`v_cmpx_eq_u32 0, v16` 0x1ffc), from where
//   the ray leaves the sphere of radius s67: origin moved and t max shortened by that distance (0x2004-0x2088).
// - Before each walk the gates at 0x9f8-0xac0 (and 0x1570-0x1638) leave v20 = -1.0, v21 = -1, v17 = -1 where the
//   position or direction is not finite.
//
// ## The sites
//
// | Site 1 | |
// |---|---|
// | E, X | 0xb98, 0x1468 |
// | Node test | 0xe00 |
// | Ray | t max v15; origin v20, v22, v23; direction v24, v25, v32 |
// | View, root | view load 0x948; root 0xafc |
// | Flags | CULL_BACK_FACING_TRIANGLES |
// | Mask | 0xd8 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 16 Hit, 18 Instance, 15 CommittedTOrEntry, 37 Zero |
// | Field loads after X | 0x14f0 Base, 0x1520 Geometry |
// | Body | C 0x11ac, J 0x130c, decision v45, Commit::Eq(u32::MAX); candidates 35 T, 17 Hit, 19 Instance; loads 0x11e0 Contribution, 0x1208 Base, 0x123c Geometry |
//
// - Entered from the `s_branch` at 0xb88; the head 0xb90 only by the back edge from 0x1464; X 0x1468 puts EXEC back.
// - Mask: instance +48 & 0xd8000000 != 0, node type not 7 (0xf44, 0xf4c): 0xd8. State word: cull multiplier 1
//   (0x10c0), back faces culled; opacity bits the instance's flags & 12 (0x10b8), decided with the triangle's opaque
//   bit (0x1198, `v_cmpx_ne_u32 1` 0x11a4): the D3D12 behaviour, no opacity flag; opaque triangles commit without the
//   body. t test: rejected when t < 0 (0x1154), the cull product < 0, or t >= v15 (0x1164); closest hit.
// - Committed: triangle v16, instance v18 (0 before the walk), t v15. The select at J: v18 = v19, v16 = v17, v15 = v35
//   where v45 == -1 (0x130c-0x132c).
// - Body: instance +52 & 0xffffff (contribution, 0x11e0) plus, where both pointers are not 0, the triangle's +48 >> 8
//   through instance +60 (0x1208, 0x123c) index a buffer (slot 0 +0x260, 0x1260). Its word decides (0x1268-0x1300):
//   bit 12 or bit 11 set rejects; with bits 14-17 all clear it commits where bit 9 is clear; otherwise it rejects and
//   keeps v26 = min(v26, t) (10000 before the walk) [I: the nearest t of a rejected class]. v26 is not read after X;
//   site 2 keeps the same in v20, which the code after X overwrites before reading.
// - Iteration cap: s86 counts iterations against s66 = CB +0x78 of the table +0x160 buffer (0x940, 0xd5c), a title
//   constant; v37 = -1 on the cap (0xd7c), which the code after X takes as a hit.
//
// | Site 2 | |
// |---|---|
// | E, X | 0x1728, 0x1fe8 |
// | Node test | 0x1980 |
// | Ray | t max v23; origin v25, v27, v28; direction v29, v30, v32 |
// | View, root | view load 0x163c; root 0x16e0 |
// | Flags | CULL_BACK_FACING_TRIANGLES |
// | Mask | 0xd8 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 16 Hit, 19 Instance, 23 CommittedTOrEntry, 21 Zero |
// | Field loads after X | 0x2a68 Base, 0x2a9c Geometry |
// | Body | C 0x1d2c, J 0x1e8c, decision v48, Commit::Eq(u32::MAX); candidates 39 T, 22 Hit, 24 Instance; loads 0x1d60 Contribution, 0x1d88 Base, 0x1dbc Geometry |
// | Pair | with site 3 |
//
// - Entered from 0x1718; the head 0x1720 only by the back edge from 0x1fe4; X 0x1fe8.
// - Mask 0xd8 (0x1ac4). Cull multiplier 1 (0x1c3c); opacity from the instance's flags (0x1c34) and the triangle's bit
//   (0x1d18, 0x1d24). t test 0 <= t < v23 (0x1cd4, 0x1ce4).
// - Committed: triangle v16, instance v19, t v23 (select 0x1e8c-0x1eac). v21 = s86 after each increment (0x1728,
//   0x1730), the count, compared with s66 after both sites (0x29dc).
// - Body as site 1's: 0x1d60 (+52), 0x1d88 (+60), 0x1dbc (triangle +48), the same buffer and decision.
//
// | Site 3 | |
// |---|---|
// | E, X | 0x2108, 0x29c8 |
// | Node test | 0x2360 |
// | Ray | t max v15; origin v25, v26, v27; direction v28, v29, v30 |
// | View, root | view load 0x948; root 0x208c |
// | Flags | CULL_BACK_FACING_TRIANGLES |
// | Mask | 0xd8 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 16 Hit, 19 Instance, 15 CommittedTOrEntry, 21 Zero |
// | Field loads after X | none |
// | Body | C 0x270c, J 0x286c, decision v46, Commit::Eq(u32::MAX); candidates 37 T, 23 Hit, 24 Instance; loads 0x2740 Contribution, 0x2768 Base, 0x279c Geometry |
// | Pair | with site 2 |
//
// - Entered from 0x20f8; the head 0x2100 only by the back edge from 0x29c4; X 0x29c8, after which 0x29d8 joins the
//   lanes of both sites.
// - Mask 0xd8 (0x24a4). Cull multiplier 1 (0x2620); opacity from the instance's flags (0x2618) and the triangle's bit
//   (0x26f8, 0x2704). t test 0 <= t < v15 (0x26b4, 0x26c4).
// - Committed: triangle v16, instance v19, t v15 (select 0x286c-0x288c); count v21 from s85 (0x2108, 0x2110).
// - Body as site 1's: 0x2740, 0x2768, 0x279c.
//
// ## After X
// - Site 1 (0x1468-0x1558): hit = v16 != 0 or v37 == -1. Where hit and not capped, the committed instance's +60
//   (0x14f0) and the triangle's +48 >> 8 (0x1520) give v17 = the geometry index [I: with the instance it names the
//   hit's material]; on the cap v17 = 0x3ff. v20 = t + 1e-4, or -1.0 on the cap (0x1538-0x1544); v21 = 0.
// - Sites 2 and 3 (0x29dc-0x2acc): hit = v16 != 0 or the count v21 >= s66. The instance's address comes from the base of
//   the view the lane's site walked (v24, v25: s62/s63 at 0x1fec, s60/s61 at 0x29cc), then +60 (0x2a68) and the
//   triangle's +48 (0x2a9c) as for site 1; v20 = v22 + 1e-4 + v23, the sphere distance plus t (0x2abc, 0x2ac4).
// - Then (0x2ad4-0x2ae8) v17 = -1.0 where the index is 0x3ff or v21 == -1, else v20; a hit with v17 > 0 is projected
//   to the screen and an image read there (0x2af8 onward) [I: screen-space colour of the reflected point].

static uint _158;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
cbuffer _40_42 : register(b0, space0)
{
    float4 _42_m0[4] : packoffset(c0);
};

// The host top level of structure view 0 (table at root parameter 1, dword 0; sites 1, 3).
uniform RaytracingAccelerationStructure _35 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 8; site 2).
uniform RaytracingAccelerationStructure _36 : register(t249, space1);
SamplerState _45 : register(s0, space0);
SamplerState _46 : register(s1, space0);

// The views the code takes from the view heap by index, typed as the translation's handles.
Buffer<float4> heap_Buffer_float4(uint i) { Buffer<float4> r = ResourceDescriptorHeap[i]; return r; }
ByteAddressBuffer heap_ByteAddressBuffer(uint i) { ByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWTexture2D<float4> heap_RWTexture2D_float4(uint i) { RWTexture2D<float4> r = ResourceDescriptorHeap[i]; return r; }
Texture2D<float4> heap_Texture2D_float4(uint i) { Texture2D<float4> r = ResourceDescriptorHeap[i]; return r; }

static uint3 gl_WorkGroupID;
static uint gl_LocalInvocationIndex;
struct SPIRV_Cross_Input
{
    uint3 gl_WorkGroupID : SV_GroupID;
    uint gl_LocalInvocationIndex : SV_GroupIndex;
};

groupshared uint _50[512];
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1538;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1868;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _1956;

void comp_main()
{
    uint _63 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint _69 = (_63 & 4294967264u) + WaveGetLaneIndex();
    uint4 _78 = asuint(_42_m0[1u]);
    uint _79 = _78.y;
    uint _81 = (gl_WorkGroupID.x << 3u) + (_69 % 8u);
    uint _84 = (gl_WorkGroupID.y << 2u) + ((_69 / 8u) % 4u);
    uint _91 = min((((_79 + 352u) >> 5u) << 2u), 2147483584u);
    uint _98 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
    bool _102 = (_98 >> 31u) != 0u;
    uint _107 = min((_102 ? 606783u : _98), 999999u);
    uint _112 = min((_102 ? (_98 << 4u) : 0u), 2147483584u) >> 2u;
    float2 _121 = asfloat(uint2(heap_ByteAddressBuffer(_107).Load<uint>(_112 * 4 + 0), heap_ByteAddressBuffer(_107).Load<uint>((_112 + 1u) * 4 + 0)));
    uint _129 = _78.x;
    uint4 _132 = asuint(_42_m0[2u]);
    uint _133 = _132.x;
    uint _134 = _132.y;
    if (!((uint(_121.x) <= _81) || (uint(_121.y) <= _84)))
    {
        uint _146 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
        bool _148 = (_146 >> 31u) != 0u;
        uint _152 = min((_148 ? 606783u : _146), 999999u);
        uint _166 = asuint(asfloat(uint3(_158, _158, heap_ByteAddressBuffer(_152).Load<uint>(((min(((_148 ? (_146 << 4u) : 0u) + 32u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z);
        uint _189 = min((((_79 + 288u) >> 5u) << 2u), 2147483584u);
        uint _190 = 1013904223u + (_84 * 2438952949u);
        uint _194 = ((_190 * 2438952949u) + (_81 * 2438952949u)) + 1013904223u;
        uint _196 = (_194 * 2438952949u) + _190;
        uint _203 = ((_194 >> 16u) ^ _194) + (((_196 >> 16u) ^ _196) * 2438952949u);
        uint _206 = ((_203 >> 16u) ^ _203) + _166;
        uint _210 = (_206 & 1u) | (_81 << 1u);
        uint _212 = ((_206 >> 1u) & 1u) | (_84 << 1u);
        float4 _213 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_129 + 2752u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_210, _212), 0u));
        float _215 = _213.x;
        bool _216 = 0.0f < _215;
        if (_216)
        {
            uint _222 = min((((_79 + 64u) >> 5u) << 2u), 2147483584u);
            uint _227 = asuint(asfloat(table_lists.Load<uint>((_222 >> 2u) * 4 + 0)));
            uint _228 = min(_227, 999999u);
            uint _238 = asuint(asfloat(view_shifts.Load<uint>((min((min(_227, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _243 = min((((_79 + 128u) >> 5u) << 2u), 2147483584u);
            uint _276 = min((((_79 + 160u) >> 5u) << 2u), 2147483584u);
            uint _304 = 8u + _238;
            float _311 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_304 < _238) ? 8u : _304), 2147483584u) >> 2u) * 4 + 0));
            uint _312 = 12u + _238;
            uint _321 = 16u + _238;
            float _328 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_321 < _238) ? 16u : _321), 2147483584u) >> 2u) * 4 + 0));
            uint _329 = 20u + _238;
            float _337 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_329 < _238) ? 20u : _329), 2147483584u) >> 2u) * 4 + 0));
            uint _338 = 24u + _238;
            float _346 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_338 < _238) ? 24u : _338), 2147483584u) >> 2u) * 4 + 0));
            uint _347 = 28u + _238;
            float _355 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_347 < _238) ? 28u : _347), 2147483584u) >> 2u) * 4 + 0));
            uint _356 = 32u + _238;
            float _363 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_356 < _238) ? 32u : _356), 2147483584u) >> 2u) * 4 + 0));
            uint _364 = 36u + _238;
            float _372 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_364 < _238) ? 36u : _364), 2147483584u) >> 2u) * 4 + 0));
            float4 _373 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_243 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_210, _212), 0u));
            float _378 = _373.w;
            uint _383 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_129 + 1536u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min((((16256u & (_212 << 7u)) | (127u & _210)) | ((_166 << 14u) & 114688u)), 134217727u)).x);
            uint _388 = min((((_129 + 896u) >> 5u) << 2u), 2147483584u);
            uint _393 = asuint(asfloat(table_lists.Load<uint>((_388 >> 2u) * 4 + 0)));
            uint _394 = min(_393, 999999u);
            uint _403 = asuint(asfloat(view_shifts.Load<uint>((min((min(_393, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _404 = 40u + _238;
            float _412 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_404 < _238) ? 40u : _404), 2147483584u) >> 2u) * 4 + 0));
            uint _413 = 44u + _238;
            float _421 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_413 < _238) ? 44u : _413), 2147483584u) >> 2u) * 4 + 0));
            uint _422 = 48u + _238;
            float _430 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_422 < _238) ? 48u : _422), 2147483584u) >> 2u) * 4 + 0));
            uint _431 = 72u + _238;
            uint _440 = 76u + _238;
            uint _449 = 80u + _238;
            float _458 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_312 < _238) ? 12u : _312), 2147483584u) >> 2u) * 4 + 0)) + 1.0f;
            uint _460 = 1804u + _403;
            uint _479 = asuint(asfloat(table_lists.Load<uint>((min((((_79 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            bool _481 = (_479 >> 31u) != 0u;
            uint _484 = _481 ? (_479 << 4u) : 0u;
            uint _485 = min((_481 ? 606783u : _479), 999999u);
            float _496 = _458 - _215;
            float _497 = 1.0f / _496;
            float _498 = _311 * _497;
            float _500 = float(asuint(asfloat(heap_ByteAddressBuffer(_394).Load<uint>((min(((_460 < _403) ? 1804u : _460), 2147483584u) >> 2u) * 4 + 0))));
            float _501 = 255.0f * _373.x;
            float _503 = 255.0f * _373.y;
            float _504 = 255.0f * _373.z;
            uint _508 = (uint(_503) << 8u) | uint(_501);
            float _518 = 0.00024420025874860584735870361328125f * float(4095u & _508);
            float _520 = 0.00024420025874860584735870361328125f * float((((uint(_504) << 16u) | _508) >> 12u) & 4095u);
            float _521 = _518 * 2.0f;
            float _523 = _521 + (-1.0f);
            float _525 = _520 * 2.0f;
            float _526 = _525 + (-1.0f);
            float _528 = 1.0f - abs(_523);
            float _531 = _528 - abs(_526);
            float _532 = (-0.0f) - _531;
            float _540 = clamp(((asuint(_532) & 2147483647u) == 0u) ? _532 : max(_532, _532), 0.0f, 1.0f);
            float _541 = (-0.0f) - _540;
            float _544 = _526 + ((0.0f <= _526) ? _541 : _540);
            float _546 = _523 + ((0.0f <= _523) ? _541 : _540);
            float _547 = _544 * _544;
            float _548 = _546 * _546;
            float _549 = _548 + _547;
            float _550 = _531 * _531;
            float _551 = _550 + _549;
            float _552 = rsqrt(_551);
            float _553 = _531 * _552;
            float _558 = _544 * _552;
            bool _562 = 0.9900000095367431640625f > abs(_553);
            float _564 = 0.5f + float((_383 >> 8u) & 255u);
            float _566 = _546 * _552;
            float _567 = 0.5f + float(_383 & 255u);
            float _571 = 0.00390625f * _564;
            float _573 = (-0.0f) * _566;
            float _574 = 0.00390625f * _567;
            float _575 = asfloat(_562 ? 0u : 1065353216u);
            float _576 = _553 * _575;
            float _577 = asfloat(_562 ? 1065353216u : 0u);
            float _578 = _558 * _577;
            float _579 = 6.283185482025146484375f * _571;
            float _581 = _558 * _575;
            float _582 = _581 + _573;
            float _584 = (-0.0f) - _576;
            float _585 = _566 * _577;
            float _586 = _585 + _584;
            float _587 = (-0.0f) - _578;
            float _588 = _553 * 0.0f;
            float _589 = _588 + _587;
            float _590 = 0.15915493667125701904296875f * _579;
            float _593 = 0.5f + float(_212);
            float _594 = _586 * _586;
            float _595 = sqrt(_574);
            uint _599 = min((_484 + 352u), 2147483584u) >> 2u;
            float4 _612 = asfloat(uint4(heap_ByteAddressBuffer(_485).Load<uint>(_599 * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_599 + 1u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_599 + 2u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_599 + 3u) * 4 + 0)));
            float _613 = _612.x;
            float _614 = _612.y;
            float _615 = _612.z;
            float _616 = _612.w;
            uint _620 = min((_484 + 368u), 2147483584u) >> 2u;
            float4 _633 = asfloat(uint4(heap_ByteAddressBuffer(_485).Load<uint>(_620 * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_620 + 1u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_620 + 2u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_620 + 3u) * 4 + 0)));
            float _634 = _633.x;
            float _635 = _633.y;
            float _636 = _633.z;
            float _637 = _633.w;
            uint _641 = min((_484 + 384u), 2147483584u) >> 2u;
            float4 _654 = asfloat(uint4(heap_ByteAddressBuffer(_485).Load<uint>(_641 * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_641 + 1u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_641 + 2u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_641 + 3u) * 4 + 0)));
            float _655 = _654.x;
            float _656 = _654.y;
            float _657 = _654.z;
            float _658 = _654.w;
            uint _662 = min((_484 + 400u), 2147483584u) >> 2u;
            float4 _675 = asfloat(uint4(heap_ByteAddressBuffer(_485).Load<uint>(_662 * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_662 + 1u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_662 + 2u) * 4 + 0), heap_ByteAddressBuffer(_485).Load<uint>((_662 + 3u) * 4 + 0)));
            float _676 = _675.x;
            float _677 = _675.y;
            float _678 = _675.z;
            float _679 = _675.w;
            float _680 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_449 < _238) ? 80u : _449), 2147483584u) >> 2u) * 4 + 0)) * _593;
            float _681 = _589 * _589;
            float _682 = _681 + _594;
            float _683 = (-0.0f) - _567;
            float _684 = 0.00390625f * _683;
            float _685 = _684 + 1.0f;
            float _686 = (-0.0f) - trunc(_590);
            float _687 = _579 * 0.15915493667125701904296875f;
            float _688 = _687 + _686;
            float _689 = 0.5f + float(_210);
            float _690 = _680 * (-2.0f);
            float _692 = _690 + 1.0f;
            float _693 = _582 * _582;
            float _694 = _693 + _682;
            float _695 = asfloat(uint2(_158, heap_ByteAddressBuffer(_485).Load<uint>(((min((_484 + 80u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y * asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_431 < _238) ? 72u : _431), 2147483584u) >> 2u) * 4 + 0));
            float _697 = _688 - round(_688);
            float _699 = (_688 == 0.0f) ? _688 : _697;
            float _700 = _699 * 6.283185482025146484375f;
            float _702 = abs(_699);
            float _706 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_440 < _238) ? 76u : _440), 2147483584u) >> 2u) * 4 + 0)) * _689;
            float _707 = _363 * _692;
            float _708 = _421 * _692;
            float _709 = rsqrt(_694);
            float _710 = _706 * 2.0f;
            float _711 = _710 + (-1.0f);
            float _717 = _595 * ((_702 == 0.25f) ? 0.0f : cos(_700));
            float _718 = _355 * _711;
            float _719 = _718 + _707;
            float _720 = _412 * _711;
            float _721 = _720 + _708;
            float _722 = _709 * _586;
            float _723 = _337 * _692;
            float _724 = _709 * _582;
            float _725 = _709 * _589;
            float _726 = _500 + _500;
            float _727 = _553 * _722;
            float _728 = sqrt(_685);
            float _729 = _566 * _724;
            float _730 = _328 * _711;
            float _731 = _730 + _723;
            float _732 = _595 * ((_702 == 0.5f) ? 0.0f : sin(_700));
            float _733 = (-0.0f) - _727;
            float _734 = _558 * _724;
            float _735 = _734 + _733;
            float _736 = _717 * _725;
            float _737 = 1.0f / _695;
            float _738 = _346 + _731;
            float _739 = _498 * _726;
            float _740 = (-0.0f) - _729;
            float _741 = _553 * _725;
            float _742 = _741 + _740;
            float _743 = _717 * _722;
            float _744 = _558 * _725;
            float _745 = _732 * _735;
            float _746 = _745 + _736;
            float _747 = _498 * _738;
            float _748 = _717 * _724;
            float _749 = _732 * _742;
            float _750 = _749 + _743;
            float _751 = _372 + _719;
            float _752 = (-0.0f) - _744;
            float _753 = _566 * _722;
            float _754 = _753 + _752;
            float _755 = _739 * _737;
            float _756 = _728 * _566;
            float _757 = _756 + _746;
            uint _758 = asuint(_757);
            float _759 = _430 + _721;
            float _760 = _498 * _751;
            float _761 = _616 * _747;
            float _762 = _732 * _754;
            float _763 = _762 + _748;
            float _764 = _757 * _755;
            float _765 = _764 + _747;
            float _766 = _728 * _558;
            float _767 = _766 + _750;
            uint _768 = asuint(_767);
            float _769 = _498 * _759;
            float _770 = _637 * _760;
            float _771 = _770 + _761;
            float _772 = _728 * _553;
            float _773 = _772 + _763;
            uint _774 = asuint(_773);
            float _775 = _616 * _765;
            float _776 = _767 * _755;
            float _777 = _776 + _760;
            float _778 = _613 * _747;
            float _779 = _614 * _747;
            float _780 = _658 * _769;
            float _781 = _780 + _771;
            float _782 = _773 * _755;
            float _783 = _782 + _769;
            float _784 = _637 * _777;
            float _785 = _784 + _775;
            float _786 = _634 * _760;
            float _787 = _786 + _778;
            float _788 = _635 * _760;
            float _789 = _788 + _779;
            float _790 = _614 * _765;
            float _791 = _613 * _765;
            float _792 = _679 + _781;
            float _793 = _658 * _783;
            float _794 = _793 + _785;
            float _795 = _655 * _769;
            float _796 = _795 + _787;
            float _798 = _635 * _777;
            float _799 = _798 + _790;
            float _800 = _634 * _777;
            float _801 = _800 + _791;
            float _802 = _656 * _769;
            float _803 = _802 + _789;
            float _804 = 1.0f / _792;
            float _805 = _679 + _794;
            uint _810 = (12616645u * ((_212 << 8u) >> 8u)) + 1013904223u;
            float _816 = _676 + _796;
            uint _817 = 1013904223u + ((_166 & 16777215u) * 12616645u);
            float _818 = _677 + _803;
            uint _822 = (_817 << 8u) >> 8u;
            uint _824 = (((_810 << 8u) >> 8u) * _822) + ((12616645u * ((_210 << 8u) >> 8u)) + 1013904223u);
            float _825 = _656 * _783;
            float _826 = _825 + _799;
            float _827 = 1.0f / _805;
            float _828 = _655 * _783;
            float _829 = _828 + _801;
            float _830 = _816 * _804;
            uint _833 = (_824 << 8u) >> 8u;
            uint _835 = (_833 * _822) + _810;
            float _836 = _818 * _804;
            float _838 = _677 + _826;
            float _839 = _676 + _829;
            uint _844 = (_833 * ((_835 << 8u) >> 8u)) + _817;
            float _845 = (-0.0f) - _836;
            float _846 = _838 * _827;
            float _847 = _846 + _845;
            float _848 = (-0.0f) - _830;
            float _849 = _839 * _827;
            float _850 = _849 + _848;
            float _854 = abs(_850);
            float _855 = abs(_847);
            uint _857 = asuint(_854);
            uint _858 = asuint(_855);
            float _864 = (((_857 | _858) & 2147483647u) == 0u) ? asfloat(_857 & _858) : max(_854, _855);
            float _868 = 1.0f / _864;
            float _875 = _615 * _747;
            float _876 = _615 * _765;
            float _879 = _636 * _760;
            float _880 = _879 + _875;
            float _881 = _636 * _777;
            float _882 = _881 + _876;
            float _885 = 1.0f - abs(asfloat((_864 == _854) ? asuint(_830) : asuint(_836)));
            float _887 = _657 * _769;
            float _888 = _887 + _880;
            float _889 = _657 * _783;
            float _890 = _889 + _882;
            float _891 = _885 * _868;
            float _893 = 5.9604644775390625e-08f * float(16777215u & ((((((_835 >> 12u) ^ _835) << 8u) >> 8u) * ((((_844 >> 12u) ^ _844) << 8u) >> 8u)) + ((_824 >> 12u) ^ _824)));
            uint _896 = 1065353216u | asuint(_891);
            float _900 = ((_896 & 2147483647u) == 0u) ? asfloat(_896) : min(1.0f, _891);
            float _901 = _845 * 0.5f;
            float _902 = _901 + 0.5f;
            float _904 = 0.25f * _893;
            float _905 = _904 + 0.25f;
            uint _906 = asuint(_905);
            float _907 = _830 * 0.5f;
            float _908 = _907 + 0.5f;
            float _910 = _847 * _900;
            float _911 = _850 * _900;
            float _912 = (-0.5f) * _910;
            float _914 = 0.5f * _911;
            float _915 = _905 * _912;
            float _916 = _915 + _902;
            float _917 = _905 * _914;
            float _918 = _917 + _908;
            uint _928 = asuint(heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_129 + 1856u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_210, _212), 0u)).y);
            float _929 = _678 + _888;
            float _940 = _929 * _804;
            uint _941 = asuint(_940);
            float _942 = _678 + _890;
            float _943 = (-0.0f) - _940;
            float _944 = _942 * _827;
            float _945 = _944 + _943;
            float _946 = _945 * _900;
            float _947 = 255.0f * _378;
            float _950 = _905 * _946;
            float _951 = _950 + _940;
            float _954 = 5.0f * abs(_946);
            float _958 = 0.25f * _954;
            float _961 = _951 - heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_276 >> 2u) * 4 + 0))), 999999u)).SampleLevel(_45, float2(_918, _916), 0.0f).x;
            float _963 = _958 + _961;
            uint _964 = (0.0f > _961) ? _906 : 0u;
            bool _966 = abs(_963) < _958;
            float _967 = (-0.0f) - _961;
            uint _970 = asuint(_967);
            float _981 = 1.0f / asfloat(_966 ? asuint((((953267991u | _970) & 2147483647u) == 0u) ? asfloat(953267991u & _970) : max(9.9999997473787516355514526367188e-05f, _967)) : _941);
            float _984 = asfloat(_966 ? asuint(_981) : _941);
            float _985 = _967 * _984;
            uint _997 = _966 ? asuint(mad(-0.25f, asfloat(_966 ? asuint(clamp(((_967 == 0.0f) || (_984 == 0.0f)) ? 0.0f : _985, 0.0f, 1.0f)) : _941), _905)) : _906;
            uint _998 = _966 ? 1065353216u : _941;
            uint _1126;
            uint _1127;
            uint _1128;
            if (_966)
            {
                _1126 = _998;
                _1127 = _997;
                _1128 = _964;
            }
            else
            {
                float _1000 = 0.25f + asfloat(_997);
                uint _1001 = asuint(_1000);
                float _1002 = _1000 * _914;
                float _1003 = _1002 + _908;
                float _1004 = _1000 * _912;
                float _1005 = _1004 + _902;
                float _1019 = _1000 * _946;
                float _1020 = _1019 + asfloat(_998);
                float _1023 = _1020 - heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_276 >> 2u) * 4 + 0))), 999999u)).SampleLevel(_45, float2(_1003, _1005), 0.0f).x;
                float _1025 = _958 + _1023;
                uint _1027 = ((0.0f == asfloat(_964)) && (0.0f > _1023)) ? _1001 : _964;
                bool _1029 = abs(_1025) < _958;
                float _1030 = _961 - _1023;
                uint _1032 = _1029 ? asuint(_1030) : _998;
                float _1044 = 1.0f / asfloat(_1029 ? asuint((((953267991u | _1032) & 2147483647u) == 0u) ? asfloat(953267991u & _1032) : max(9.9999997473787516355514526367188e-05f, asfloat(_1032))) : _998);
                float _1047 = (-0.0f) - _1023;
                float _1048 = asfloat(_1029 ? asuint(_1044) : asuint(_954));
                float _1049 = _1047 * _1048;
                uint _1060 = _1029 ? asuint(mad(-0.25f, asfloat(_1029 ? asuint(clamp(((_1047 == 0.0f) || (_1048 == 0.0f)) ? 0.0f : _1049, 0.0f, 1.0f)) : _998), _1000)) : _1001;
                uint _1061 = _1029 ? 1065353216u : _998;
                uint _2864;
                uint _2865;
                uint _2866;
                if (_1029)
                {
                    _2864 = _1061;
                    _2865 = _1060;
                    _2866 = _1027;
                }
                else
                {
                    float _1063 = 0.25f + asfloat(_1060);
                    float _1065 = _1063 * _914;
                    float _1066 = _1065 + _908;
                    float _1067 = _1063 * _912;
                    float _1068 = _1067 + _902;
                    float _1070 = _1063 * _946;
                    float _1071 = _1070 + asfloat(_1061);
                    float4 _1081 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_276 >> 2u) * 4 + 0))), 999999u)).SampleLevel(_45, float2(_1066, _1068), 0.0f);
                    float _1083 = _1081.x;
                    uint _1084 = asuint(_1083);
                    float _1087 = _1071 - _1083;
                    float _1089 = _958 + _1087;
                    bool _1093 = abs(_1089) < _958;
                    float _1094 = _1023 - _1087;
                    uint _1096 = _1093 ? asuint(_1094) : _1084;
                    float _1109 = 1.0f / asfloat(_1093 ? asuint((((953267991u | _1096) & 2147483647u) == 0u) ? asfloat(953267991u & _1096) : max(9.9999997473787516355514526367188e-05f, asfloat(_1096))) : _1084);
                    float _1112 = (-0.0f) - _1087;
                    float _1113 = asfloat(_1093 ? asuint(_1109) : _1084);
                    float _1114 = _1112 * _1113;
                    _2864 = _1093 ? 1065353216u : 0u;
                    _2865 = _1093 ? asuint(mad(-0.25f, asfloat(_1093 ? asuint(clamp(((_1112 == 0.0f) || (_1113 == 0.0f)) ? 0.0f : _1114, 0.0f, 1.0f)) : _1084), _1063)) : 1065353216u;
                    _2866 = ((0.0f == asfloat(_1027)) && (0.0f > _1087)) ? asuint(_1063) : _1027;
                }
                _1126 = _2864;
                _1127 = _2865;
                _1128 = _2866;
            }
            bool _1130 = 1.0f > asfloat(_1126);
            uint _1226;
            uint _1227;
            uint _1228;
            if (_1130)
            {
                _1226 = _1130 ? 3212836864u : asuint(_796);
                _1227 = asuint(_908);
                _1228 = asuint(_902);
            }
            else
            {
                float _1138 = asfloat(_1127);
                float _1143 = clamp(((_1127 & 2147483647u) == 0u) ? _1138 : max(_1138, _1138), 0.0f, 1.0f);
                float _1144 = mad(_1143, _914, _908);
                float _1145 = mad(_1143, _912, _902);
                float4 _1156 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_276 >> 2u) * 4 + 0))), 999999u)).GatherRed(_45, float2(_1144, _1145));
                float _1157 = _1156.x;
                float _1159 = _1156.y;
                float _1161 = _1156.z;
                float _1163 = _1156.w;
                float _1165 = 1.0f - _1145;
                float _1166 = mad(_1144, 2.0f, -1.0f);
                float _1167 = mad(_1165, 2.0f, -1.0f);
                float _1173 = mad(_412, _1166, mad(_421, _1167, _430));
                uint _1176 = asuint(_1157) | asuint(_1159);
                float _1180 = ((_1176 & 2147483647u) == 0u) ? asfloat(_1176) : min(_1157, _1159);
                uint _1183 = asuint(_1180) | asuint(_1161);
                float _1187 = ((_1183 & 2147483647u) == 0u) ? asfloat(_1183) : min(_1180, _1161);
                uint _1190 = asuint(_1187) | asuint(_1163);
                float _1195 = _458 - (((_1190 & 2147483647u) == 0u) ? asfloat(_1190) : min(_1187, _1163));
                float _1196 = 1.0f / _1195;
                float _1197 = _311 * _1196;
                float _1201 = ((_311 == 0.0f) || (_1196 == 0.0f)) ? 0.0f : _1197;
                float _1202 = (-0.0f) - _747;
                float _1203 = mad(mad(_328, _1166, mad(_337, _1167, _346)), _1201, _1202);
                float _1204 = (-0.0f) - _760;
                float _1205 = mad(mad(_355, _1166, mad(_363, _1167, _372)), _1201, _1204);
                float _1207 = (-0.0f) - _769;
                float _1208 = mad(_1173, _1201, _1207);
                float _1209 = _1203 * _1203;
                float _1214 = sqrt(mad(_1208, _1208, mad(_1205, _1205, (_1203 == 0.0f) ? 0.0f : _1209)));
                uint _1215 = asuint(_1214);
                _1226 = asuint((((981668463u | _1215) & 2147483647u) == 0u) ? asfloat(981668463u & _1215) : max(0.001000000047497451305389404296875f, _1214));
                _1227 = asuint(_1205);
                _1228 = asuint(_1173);
            }
            uint _2142;
            if ((1.0f <= asfloat(_1130 ? ((_1130 && (0.0f == asfloat(_1128))) ? 1065353216u : 0u) : _1126)) || (3u == (7u & _928)))
            {
                _2142 = _1226;
            }
            else
            {
                uint _2785;
                if ((1u == (1u & (uint((_378 == 0.0f) ? 0.0f : _947) >> 7u))) || (3u == (23u & _928)))
                {
                    _2785 = _1226;
                }
                else
                {
                    float _1238 = _751 * _751;
                    bool _1239 = _751 == 0.0f;
                    float _1241 = 0.00200000009499490261077880859375f * _751;
                    float _1243 = _1239 ? 0.0f : _1241;
                    uint _1248 = min((((_129 + 608u) >> 5u) << 2u), 2147483584u);
                    float _1250 = 0.00200000009499490261077880859375f * _738;
                    float _1252 = (_738 == 0.0f) ? 0.0f : _1250;
                    float _1256 = ((_498 == 0.0f) || (_726 == 0.0f)) ? 0.0f : _739;
                    uint _1261 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
                    bool _1263 = (_1261 >> 31u) != 0u;
                    uint _1267 = min((_1263 ? 606783u : _1261), 999999u);
                    float _1281 = 0.00200000009499490261077880859375f * _759;
                    float _1283 = (_759 == 0.0f) ? 0.0f : _1281;
                    uint _1288 = asuint(asfloat(table_lists.Load<uint>((_388 >> 2u) * 4 + 0)));
                    uint _1289 = min(_1288, 999999u);
                    uint _1298 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1288, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _1299 = 1992u + _1298;
                    float _1307 = asfloat(heap_ByteAddressBuffer(_1289).Load<uint>((min(((_1299 < _1298) ? 1992u : _1299), 2147483584u) >> 2u) * 4 + 0));
                    // The walks' iteration cap: dword +0x78 of the buffer at table +0x160 (console 0x940, s66), read as
                    // the translation reads it after sites 2 and 3.
                    uint walk_cap = asuint(asfloat(uint3(_158, _158, heap_ByteAddressBuffer(_1267).Load<uint>(((min(((_1263 ? (_1261 << 4u) : 0u) + 112u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z);
                    float _1308 = _1256 * _737;
                    float _1312 = ((_1256 == 0.0f) || (_737 == 0.0f)) ? 0.0f : _1308;
                    float _1314 = rsqrt(mad(_759, _759, mad(_738, _738, _1239 ? 0.0f : _1238)));
                    uint _1316 = (0.0f <= _1312) ? asuint(_1312) : 1176256512u;
                    float _1318 = _1252 * _1314;
                    bool _1320 = _1314 == 0.0f;
                    float _1323 = _1243 * _1314;
                    float _1327 = _1283 * _1314;
                    float _1330 = ((_1283 == 0.0f) || _1320) ? 0.0f : _1327;
                    float _1332 = (-0.0f) - (((_1252 == 0.0f) || _1320) ? 0.0f : _1318);
                    float _1333 = mad(0.999499976634979248046875f, _747, _1332);
                    uint _1335 = asuint(_1333);
                    float _1336 = (-0.0f) - (((_1243 == 0.0f) || _1320) ? 0.0f : _1323);
                    float _1337 = mad(0.999499976634979248046875f, _760, _1336);
                    uint _1338 = asuint(_1337);
                    float _1339 = (-0.0f) - _1330;
                    float _1340 = mad(0.999499976634979248046875f, _769, _1339);
                    uint _1341 = asuint(_1340);
                    uint _1343 = (_1335 >> 23u) & 255u;
                    bool _1348 = _1343 == 255u;
                    bool _1349 = (_1335 & 8388607u) == 0u;
                    uint _1356 = _1348 ? 9u : ((_1343 == 0u) ? (_1349 ? 6u : 7u) : 8u);
                    uint _1365 = ((!_1349) && _1348) ? uint((_1335 & 4194304u) != 0u) : (((_1335 >> 31u) != 0u) ? (11u - _1356) : _1356);
                    bool _1368 = ((3u >> _1365) & 1u) != 0u;
                    float _1369 = _1337 * _1337;
                    uint _1373 = (_1338 >> 23u) & 255u;
                    bool _1377 = _1373 == 255u;
                    bool _1378 = (_1338 & 8388607u) == 0u;
                    uint _1383 = _1377 ? 9u : ((_1373 == 0u) ? (_1378 ? 6u : 7u) : 8u);
                    uint _1390 = ((!_1378) && _1377) ? uint((_1338 & 4194304u) != 0u) : (((_1338 >> 31u) != 0u) ? (11u - _1383) : _1383);
                    bool _1393 = ((3u >> _1390) & 1u) != 0u;
                    uint _1395 = (_1341 >> 23u) & 255u;
                    bool _1399 = _1395 == 255u;
                    bool _1400 = (_1341 & 8388607u) == 0u;
                    uint _1405 = _1399 ? 9u : ((_1395 == 0u) ? (_1400 ? 6u : 7u) : 8u);
                    uint _1412 = ((!_1400) && _1399) ? uint((_1341 & 4194304u) != 0u) : (((_1341 >> 31u) != 0u) ? (11u - _1405) : _1405);
                    bool _1415 = ((3u >> _1412) & 1u) != 0u;
                    bool _1420 = sqrt(mad(_1340, _1340, mad(_1333, _1333, (_1337 == 0.0f) ? 0.0f : _1369))) > abs(_1307);
                    uint _1684;
                    uint _1685;
                    uint _1686;
                    uint _1687;
                    uint _1688;
                    uint _1689;
                    uint _1690;
                    bool _2760;
                    bool _2872;
                    if (_1420)
                    {
                        uint _2826;
                        uint _2832;
                        uint _2838;
                        uint _2844;
                        uint _2850;
                        uint _2856;
                        uint _2862;
                        bool _2871;
                        bool _2888;
                        if (_1368 || (_1393 || _1415))
                        {
                            _2826 = _1338;
                            _2832 = _1341;
                            _2838 = _1335;
                            _2844 = _1316;
                            _2850 = 4294967295u;
                            _2856 = 3212836864u;
                            _2862 = 4294967295u;
                            _2871 = false;
                            _2888 = true;
                        }
                        else
                        {
                            uint _2825;
                            uint _2831;
                            uint _2837;
                            uint _2843;
                            uint _2849;
                            uint _2855;
                            uint _2861;
                            bool _2870;
                            bool _2887;
                            if ((((516u >> _1390) & 1u) != 0u) || ((((516u >> _1365) & 1u) != 0u) || (((516u >> _1412) & 1u) != 0u)))
                            {
                                _2825 = _1338;
                                _2831 = _1341;
                                _2837 = _1335;
                                _2843 = _1316;
                                _2849 = 4294967295u;
                                _2855 = 3212836864u;
                                _2861 = 4294967295u;
                                _2870 = false;
                                _2887 = true;
                            }
                            else
                            {
                                uint _1436 = (_768 >> 23u) & 255u;
                                bool _1440 = _1436 == 255u;
                                bool _1441 = (_768 & 8388607u) == 0u;
                                uint _1446 = _1440 ? 9u : ((_1436 == 0u) ? (_1441 ? 6u : 7u) : 8u);
                                uint _1453 = ((!_1441) && _1440) ? uint((_768 & 4194304u) != 0u) : (((_768 >> 31u) != 0u) ? (11u - _1446) : _1446);
                                uint _1458 = (_758 >> 23u) & 255u;
                                bool _1462 = _1458 == 255u;
                                bool _1463 = (_758 & 8388607u) == 0u;
                                uint _1468 = _1462 ? 9u : ((_1458 == 0u) ? (_1463 ? 6u : 7u) : 8u);
                                uint _1475 = ((!_1463) && _1462) ? uint((_758 & 4194304u) != 0u) : (((_758 >> 31u) != 0u) ? (11u - _1468) : _1468);
                                uint _1480 = (_774 >> 23u) & 255u;
                                bool _1484 = _1480 == 255u;
                                bool _1485 = (_774 & 8388607u) == 0u;
                                uint _1490 = _1484 ? 9u : ((_1480 == 0u) ? (_1485 ? 6u : 7u) : 8u);
                                uint _1497 = ((!_1485) && _1484) ? uint((_774 & 4194304u) != 0u) : (((_774 >> 31u) != 0u) ? (11u - _1490) : _1490);
                                uint _2824;
                                uint _2830;
                                uint _2836;
                                uint _2842;
                                uint _2848;
                                uint _2854;
                                uint _2860;
                                bool _2869;
                                bool _2886;
                                if ((((3u >> _1453) & 1u) != 0u) || ((((3u >> _1475) & 1u) != 0u) || (((3u >> _1497) & 1u) != 0u)))
                                {
                                    _2824 = _1338;
                                    _2830 = _1341;
                                    _2836 = _1335;
                                    _2842 = _1316;
                                    _2848 = 4294967295u;
                                    _2854 = 3212836864u;
                                    _2860 = 4294967295u;
                                    _2869 = false;
                                    _2886 = true;
                                }
                                else
                                {
                                    uint _2823;
                                    uint _2829;
                                    uint _2835;
                                    uint _2841;
                                    uint _2847;
                                    uint _2853;
                                    uint _2859;
                                    bool _2868;
                                    bool _2885;
                                    if ((((516u >> _1453) & 1u) != 0u) || ((((516u >> _1475) & 1u) != 0u) || (((516u >> _1497) & 1u) != 0u)))
                                    {
                                        _2823 = _1338;
                                        _2829 = _1341;
                                        _2835 = _1335;
                                        _2841 = _1316;
                                        _2847 = 4294967295u;
                                        _2853 = 3212836864u;
                                        _2859 = 4294967295u;
                                        _2868 = false;
                                        _2885 = true;
                                    }
                                    else
                                    {
                                        float _1517 = mad(9.9999997473787516355514526367188e-05f, _773, _1340);
                                        float _1519 = mad(9.9999997473787516355514526367188e-05f, _767, _1337);
                                        float _1521 = mad(9.9999997473787516355514526367188e-05f, _757, _1333);
                                        uint _1522 = asuint(_1521);
                                        _50[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                                        float _1535 = asfloat(_1316);
                                        bool _1569 = ((((((0.0f <= _1535) && (!(isnan(_1521) || isnan(_1521)))) && (!(isnan(_1519) || isnan(_1519)))) && (!(isnan(_1517) || isnan(_1517)))) && (!(isnan(_757) || isnan(_757)))) && (!(isnan(_767) || isnan(_767)))) && (!(isnan(_773) || isnan(_773)));
                                        if (_1569)
                                        {
                                            RayDesc _6ident = {float3(_1521, _1519, _1517), 0.0f, float3(_757, _767, _773), _1535};
                                            // Site 1 (console entry 0xb98): structure view 0, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xd8; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                            _1538.TraceRayInline(_35, 16u, 216u, _6ident);
                                        }
                                        uint site1_count = 0u;
                                        uint site1_cap = 0u;
                                        for (;;)
                                        {
                                            bool _1576;
                                            if (_1569)
                                            {
                                                bool _1575 = _1538.Proceed();
                                                _1576 = _1575;
                                            }
                                            else
                                            {
                                                _1576 = false;
                                            }
                                            if (!(0u != uint(_1576)))
                                            {
                                                break;
                                            }
                                            // The title's stop (console 0xd54 counts, 0xd5c compares with the cap): the
                                            // count reaching the cap ends the walk with the cap flag all ones (0xd7c).
                                            site1_count = site1_count + 1u;
                                            if (walk_cap <= site1_count)
                                            {
                                                _1538.Abort();
                                                site1_cap = 4294967295u;
                                                break;
                                            }
                                            uint _1623 = _1538.CandidateInstanceContributionToHitGroupIndex();
                                            uint _1624 = _1538.CandidateGeometryIndex();
                                            uint _1629 = (((_1624 << 8u) >> 8u) + (16777215u & _1623)) * 116u;
                                            uint _1635 = asuint(asfloat(table_lists.Load<uint>((_1248 >> 2u) * 4 + 0)));
                                            uint _1643 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1635, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _1644 = _1629 + _1643;
                                            uint _1647 = min(_1635, 999999u);
                                            uint _1654 = asuint(asfloat(heap_ByteAddressBuffer(_1647).Load<uint>((min(((_1644 < _1643) ? _1629 : _1644), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _1674;
                                            if (0u == (4096u & _1654))
                                            {
                                                uint _1658 = 2048u & _1654;
                                                bool _1660 = 0u == _1658;
                                                uint _1671;
                                                if (_1660)
                                                {
                                                    uint _1661 = 245760u & _1654;
                                                    bool _1663 = 0u == _1661;
                                                    uint _2863;
                                                    if (_1663)
                                                    {
                                                        _2863 = _1663 ? ((_1663 && (0u == (_1663 ? (512u & _1654) : _1654))) ? 4294967295u : 0u) : _1661;
                                                    }
                                                    else
                                                    {
                                                        _2863 = 0u;
                                                    }
                                                    _1671 = _2863;
                                                }
                                                else
                                                {
                                                    _1671 = _1658;
                                                }
                                                _1674 = (!_1660) ? 0u : _1671;
                                            }
                                            else
                                            {
                                                _1674 = 0u;
                                            }
                                            if (_1674 == 4294967295u)
                                            {
                                                _1538.CommitNonOpaqueTriangleHit();
                                            }
                                        }
                                        uint _2822;
                                        uint _2828;
                                        uint _2834;
                                        uint _2840;
                                        uint _2846;
                                        uint _2852;
                                        uint _2858;
                                        bool _2884;
                                        {
                                            bool _1585;
                                            float _1586;
                                            uint _1587;
                                            if (_1569)
                                            {
                                                uint _1580 = _1538.CommittedStatus();
                                                float _1582 = _1538.CommittedRayT();
                                                uint _1583 = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (_1580 == 1u)
                                                {
                                                    _1583 = _1538.CommittedGeometryIndex();
                                                }
                                                _1585 = _1580 == 1u;
                                                _1586 = _1582;
                                                _1587 = _1583 << 8u;
                                            }
                                            else
                                            {
                                                _1585 = false;
                                                _1586 = 0.0f;
                                                _1587 = 0u;
                                            }
                                            uint _1590 = uint(_1585);
                                            uint _1591 = _1585 ? asuint(_1586) : _1316;
                                            // The walk's cap flag counts as a hit (0x1470, 0x1484), and the cap's
                                            // result is index 0x3ff (0x14ac) with no structure read (0x14d4) and t -1.0
                                            // (0x1544).
                                            bool _1592 = (4294967295u == site1_cap) || (0u != _1590);
                                            uint _2821;
                                            uint _2827;
                                            uint _2833;
                                            uint _2839;
                                            uint _2845;
                                            uint _2851;
                                            uint _2857;
                                            if (_1592 ? false : true)
                                            {
                                                _2821 = asuint(_1519);
                                                _2827 = asuint(_1517);
                                                _2833 = _1522;
                                                _2839 = _1591;
                                                _2845 = 4294967295u;
                                                _2851 = 3212836864u;
                                                _2857 = 4294967295u;
                                            }
                                            else
                                            {
                                                uint64_t _1598 = uint64_t(_1590 >> 3u) << 6ull;
                                                uint _1600 = uint(_1598);
                                                uint _1603 = uint(_1598 >> 32ull);
                                                bool _1610 = 0u == _1590;
                                                uint _1618;
                                                uint _1619;
                                                if ((4294967295u == site1_cap) || (_1592 ? _1610 : true))
                                                {
                                                    _1618 = ((_134 & 255u) + _1603) + uint(_1592 ? ((_1600 + (_133 & 4294967040u)) < _1600) : false);
                                                    _1619 = (4294967295u == site1_cap) ? 1023u : 0u;
                                                }
                                                else
                                                {
                                                    _1618 = _1603 + uint(_1592 && (_1610 ? false : (_1600 < 0u)));
                                                    _1619 = (_1585 ? _1587 : 0u) >> 8u;
                                                }
                                                float _1621 = 9.9999997473787516355514526367188e-05f + asfloat(_1591);
                                                uint _1622 = asuint(_1621);
                                                _2821 = _1622;
                                                _2827 = _1618;
                                                _2833 = _1522;
                                                _2839 = _1591;
                                                _2845 = _1619;
                                                _2851 = (4294967295u == site1_cap) ? 3212836864u : _1622;
                                                _2857 = 0u;
                                            }
                                            _2822 = _2821;
                                            _2828 = _2827;
                                            _2834 = _2833;
                                            _2840 = _2839;
                                            _2846 = _2845;
                                            _2852 = _2851;
                                            _2858 = _2857;
                                            _2884 = true;
                                        }
                                        _2823 = _2822;
                                        _2829 = _2828;
                                        _2835 = _2834;
                                        _2841 = _2840;
                                        _2847 = _2846;
                                        _2853 = _2852;
                                        _2859 = _2858;
                                        _2868 = false;
                                        _2885 = _2884;
                                    }
                                    _2824 = _2823;
                                    _2830 = _2829;
                                    _2836 = _2835;
                                    _2842 = _2841;
                                    _2848 = _2847;
                                    _2854 = _2853;
                                    _2860 = _2859;
                                    _2869 = _2868;
                                    _2886 = _2885;
                                }
                                _2825 = _2824;
                                _2831 = _2830;
                                _2837 = _2836;
                                _2843 = _2842;
                                _2849 = _2848;
                                _2855 = _2854;
                                _2861 = _2860;
                                _2870 = _2869;
                                _2887 = _2886;
                            }
                            _2826 = _2825;
                            _2832 = _2831;
                            _2838 = _2837;
                            _2844 = _2843;
                            _2850 = _2849;
                            _2856 = _2855;
                            _2862 = _2861;
                            _2871 = _2870;
                            _2888 = _2887;
                        }
                        _1684 = _2826;
                        _1685 = _2832;
                        _1686 = _2838;
                        _1687 = _2844;
                        _1688 = _2850;
                        _1689 = _2856;
                        _1690 = _2862;
                        _2872 = _2871;
                        _2760 = _2888;
                    }
                    else
                    {
                        _1684 = _1338;
                        _1685 = _1341;
                        _1686 = _1335;
                        _1687 = _1316;
                        _1688 = asuint(_1330);
                        _1689 = _1227;
                        _1690 = _1228;
                        _2872 = false;
                        _2760 = true;
                    }
                    bool _2758;
                    uint _2784;
                    if (_2760)
                    {
                        uint _2135;
                        uint _2136;
                        uint _2137;
                        bool _2764;
                        bool _2882;
                        if (_1420)
                        {
                            _2135 = _1688;
                            _2136 = _1689;
                            _2137 = _1690;
                            _2882 = _2872;
                            _2764 = true;
                        }
                        else
                        {
                            uint _2792;
                            uint _2799;
                            uint _2806;
                            bool _2881;
                            bool _2895;
                            if (_1368 || (_1393 || _1415))
                            {
                                _2792 = 4294967295u;
                                _2799 = 3212836864u;
                                _2806 = 4294967295u;
                                _2881 = _2872;
                                _2895 = true;
                            }
                            else
                            {
                                uint _1695 = (_1684 >> 23u) & 255u;
                                bool _1699 = _1695 == 255u;
                                bool _1700 = (_1684 & 8388607u) == 0u;
                                uint _1705 = _1699 ? 9u : ((_1695 == 0u) ? (_1700 ? 6u : 7u) : 8u);
                                uint _1718 = (_1686 >> 23u) & 255u;
                                bool _1722 = _1718 == 255u;
                                bool _1723 = (_1686 & 8388607u) == 0u;
                                uint _1728 = _1722 ? 9u : ((_1718 == 0u) ? (_1723 ? 6u : 7u) : 8u);
                                uint _1741 = (_1685 >> 23u) & 255u;
                                bool _1745 = _1741 == 255u;
                                bool _1746 = (_1685 & 8388607u) == 0u;
                                uint _1751 = _1745 ? 9u : ((_1741 == 0u) ? (_1746 ? 6u : 7u) : 8u);
                                uint _2791;
                                uint _2798;
                                uint _2805;
                                bool _2880;
                                bool _2894;
                                if ((((516u >> (((!_1700) && _1699) ? uint((_1684 & 4194304u) != 0u) : (((_1684 >> 31u) != 0u) ? (11u - _1705) : _1705))) & 1u) != 0u) || ((((516u >> (((!_1723) && _1722) ? uint((_1686 & 4194304u) != 0u) : (((_1686 >> 31u) != 0u) ? (11u - _1728) : _1728))) & 1u) != 0u) || (((516u >> (((!_1746) && _1745) ? uint((_1685 & 4194304u) != 0u) : (((_1685 >> 31u) != 0u) ? (11u - _1751) : _1751))) & 1u) != 0u)))
                                {
                                    _2791 = 4294967295u;
                                    _2798 = 3212836864u;
                                    _2805 = 4294967295u;
                                    _2880 = _2872;
                                    _2894 = true;
                                }
                                else
                                {
                                    uint _1765 = (_768 >> 23u) & 255u;
                                    bool _1769 = _1765 == 255u;
                                    bool _1770 = (_768 & 8388607u) == 0u;
                                    uint _1775 = _1769 ? 9u : ((_1765 == 0u) ? (_1770 ? 6u : 7u) : 8u);
                                    uint _1782 = ((!_1770) && _1769) ? uint((_768 & 4194304u) != 0u) : (((_768 >> 31u) != 0u) ? (11u - _1775) : _1775);
                                    uint _1787 = (_758 >> 23u) & 255u;
                                    bool _1791 = _1787 == 255u;
                                    bool _1792 = (_758 & 8388607u) == 0u;
                                    uint _1797 = _1791 ? 9u : ((_1787 == 0u) ? (_1792 ? 6u : 7u) : 8u);
                                    uint _1804 = ((!_1792) && _1791) ? uint((_758 & 4194304u) != 0u) : (((_758 >> 31u) != 0u) ? (11u - _1797) : _1797);
                                    uint _1809 = (_774 >> 23u) & 255u;
                                    bool _1813 = _1809 == 255u;
                                    bool _1814 = (_774 & 8388607u) == 0u;
                                    uint _1819 = _1813 ? 9u : ((_1809 == 0u) ? (_1814 ? 6u : 7u) : 8u);
                                    uint _1826 = ((!_1814) && _1813) ? uint((_774 & 4194304u) != 0u) : (((_774 >> 31u) != 0u) ? (11u - _1819) : _1819);
                                    uint _2790;
                                    uint _2797;
                                    uint _2804;
                                    bool _2879;
                                    bool _2893;
                                    if ((((3u >> _1782) & 1u) != 0u) || ((((3u >> _1804) & 1u) != 0u) || (((3u >> _1826) & 1u) != 0u)))
                                    {
                                        _2790 = 4294967295u;
                                        _2797 = 3212836864u;
                                        _2804 = 4294967295u;
                                        _2879 = _2872;
                                        _2893 = true;
                                    }
                                    else
                                    {
                                        uint _2789;
                                        uint _2796;
                                        uint _2803;
                                        bool _2878;
                                        bool _2892;
                                        if ((((516u >> _1782) & 1u) != 0u) || ((((516u >> _1804) & 1u) != 0u) || (((516u >> _1826) & 1u) != 0u)))
                                        {
                                            _2789 = 4294967295u;
                                            _2796 = 3212836864u;
                                            _2803 = 4294967295u;
                                            _2878 = _2872;
                                            _2892 = true;
                                        }
                                        else
                                        {
                                            float _1843 = mad(9.9999997473787516355514526367188e-05f, _773, asfloat(_1685));
                                            float _1844 = mad(9.9999997473787516355514526367188e-05f, _767, asfloat(_1684));
                                            float _1845 = mad(9.9999997473787516355514526367188e-05f, _757, asfloat(_1686));
                                            uint64_t _1852 = (uint64_t(_132.w) | (uint64_t(asuint(_42_m0[3u]).x & 65535u) << 32ull)) >> 8ull;
                                            uint _1854 = uint(_1852);
                                            uint _1856 = uint(_1852 >> 32ull);
                                            uint _1865 = (countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u;
                                            _50[_1865] = 4294967295u;
                                            float _1867 = asfloat(_1687);
                                            bool _1888 = !(isnan(_757) || isnan(_757));
                                            bool _1893 = !(isnan(_767) || isnan(_767));
                                            bool _1898 = !(isnan(_773) || isnan(_773));
                                            bool _1899 = ((((((0.0f <= _1867) && (!(isnan(_1845) || isnan(_1845)))) && (!(isnan(_1844) || isnan(_1844)))) && (!(isnan(_1843) || isnan(_1843)))) && _1888) && _1893) && _1898;
                                            if (_1899)
                                            {
                                                RayDesc _7ident = {float3(_1845, _1844, _1843), 0.0f, float3(_757, _767, _773), _1867};
                                                // Site 2 (console entry 0x1728): structure view 1, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xd8; its candidate body runs in the Proceed() loop.
                                                _1868.TraceRayInline(_36, 16u, 216u, _7ident);
                                            }
                                            uint site23_count = 0u;
                                            for (;;)
                                            {
                                                bool _1905;
                                                if (_1899)
                                                {
                                                    bool _1904 = _1868.Proceed();
                                                    _1905 = _1904;
                                                }
                                                else
                                                {
                                                    _1905 = false;
                                                }
                                                if (!(0u != uint(_1905)))
                                                {
                                                    break;
                                                }
                                                // The title's stop (console 0x1728 counts, 0x18ec compares with the
                                                // cap): the walk goes on while the count is below the cap; the count is
                                                // read after site 2 or 3 (0x29dc).
                                                site23_count = site23_count + 1u;
                                                if (!(walk_cap > site23_count))
                                                {
                                                    _1868.Abort();
                                                    break;
                                                }
                                                uint _2085 = _1868.CandidateInstanceContributionToHitGroupIndex();
                                                uint _2086 = _1868.CandidateGeometryIndex();
                                                uint _2091 = (((_2086 << 8u) >> 8u) + (16777215u & _2085)) * 116u;
                                                uint _2096 = asuint(asfloat(table_lists.Load<uint>((_1248 >> 2u) * 4 + 0)));
                                                uint _2104 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2096, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _2105 = _2091 + _2104;
                                                uint _2108 = min(_2096, 999999u);
                                                uint _2115 = asuint(asfloat(heap_ByteAddressBuffer(_2108).Load<uint>((min(((_2105 < _2104) ? _2091 : _2105), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _2132;
                                                if (0u == (4096u & _2115))
                                                {
                                                    uint _2118 = 2048u & _2115;
                                                    bool _2119 = 0u == _2118;
                                                    uint _2129;
                                                    if (_2119)
                                                    {
                                                        uint _2120 = 245760u & _2115;
                                                        bool _2121 = 0u == _2120;
                                                        uint _2807;
                                                        if (_2121)
                                                        {
                                                            _2807 = _2121 ? ((_2121 && (0u == (_2121 ? (512u & _2115) : _2115))) ? 4294967295u : 0u) : _2120;
                                                        }
                                                        else
                                                        {
                                                            _2807 = 0u;
                                                        }
                                                        _2129 = _2807;
                                                    }
                                                    else
                                                    {
                                                        _2129 = _2118;
                                                    }
                                                    _2132 = (!_2119) ? 0u : _2129;
                                                }
                                                else
                                                {
                                                    _2132 = 0u;
                                                }
                                                if (_2132 == 4294967295u)
                                                {
                                                    _1868.CommitNonOpaqueTriangleHit();
                                                }
                                            }
                                            uint _2788;
                                            uint _2795;
                                            uint _2802;
                                            bool _2877;
                                            bool _2891;
                                            {
                                                bool _1913;
                                                float _1914;
                                                uint _1915;
                                                if (_1899)
                                                {
                                                    uint _1908 = _1868.CommittedStatus();
                                                    float _1910 = _1868.CommittedRayT();
                                                    uint _1911 = 0u;
                                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                    [branch] if (_1908 == 1u)
                                                    {
                                                        _1911 = _1868.CommittedGeometryIndex();
                                                    }
                                                    _1913 = _1908 == 1u;
                                                    _1914 = _1910;
                                                    _1915 = _1911 << 8u;
                                                }
                                                else
                                                {
                                                    _1913 = false;
                                                    _1914 = 0.0f;
                                                    _1915 = 0u;
                                                }
                                                uint _1917 = _1913 ? _1915 : 0u;
                                                uint _1918 = uint(_1913);
                                                uint _1919 = _1913 ? asuint(_1914) : _1687;
                                                uint _1996;
                                                uint _1997;
                                                uint _1998;
                                                uint _1999;
                                                uint _2000;
                                                uint _2001;
                                                bool _2768;
                                                bool _2876;
                                                if (0u == _1918)
                                                {
                                                    uint _1939;
                                                    if (_1307 <= 0.0f)
                                                    {
                                                        _1939 = 0u;
                                                    }
                                                    else
                                                    {
                                                        float _1922 = _1844 * _1844;
                                                        bool _1923 = _1844 == 0.0f;
                                                        float _1925 = _1844 * _767;
                                                        float _1932 = mad(_1843, _773, mad(_1845, _757, (_1923 || (_767 == 0.0f)) ? 0.0f : _1925));
                                                        float _1933 = (-0.0f) - mad(_1843, _1843, mad(_1845, _1845, _1923 ? 0.0f : _1922));
                                                        float _1937 = sqrt(mad(_1932, _1932, mad(_1307, _1307, _1933))) - _1932;
                                                        _1939 = asuint(_1937);
                                                    }
                                                    float _1940 = asfloat(_1939);
                                                    float _1941 = _1867 - _1940;
                                                    uint _2810;
                                                    uint _2812;
                                                    uint _2814;
                                                    uint _2816;
                                                    uint _2818;
                                                    uint _2820;
                                                    bool _2875;
                                                    bool _2897;
                                                    if (0.0f < _1941)
                                                    {
                                                        float _1944 = mad(_1940, _757, _1845);
                                                        float _1945 = mad(_1940, _767, _1844);
                                                        float _1946 = mad(_1940, _773, _1843);
                                                        uint64_t _1952 = (uint64_t(_133) | (uint64_t(_134 & 65535u) << 32ull)) >> 8ull;
                                                        _50[_1865] = 4294967295u;
                                                        bool _1975 = ((((((0.0f <= _1941) && (!(isnan(_1944) || isnan(_1944)))) && (!(isnan(_1945) || isnan(_1945)))) && (!(isnan(_1946) || isnan(_1946)))) && _1888) && _1893) && _1898;
                                                        if (_1975)
                                                        {
                                                            RayDesc _8ident = {float3(_1944, _1945, _1946), 0.0f, float3(_757, _767, _773), _1941};
                                                            // Site 3 (console entry 0x2108): structure view 0, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0xd8; its candidate body runs in the Proceed() loop; told by the diagnostics build's counters.
                                                            _1956.TraceRayInline(_35, 16u, 216u, _8ident);
                                                        }
                                                        site23_count = 0u;
                                                        for (;;)
                                                        {
                                                            bool _1981;
                                                            if (_1975)
                                                            {
                                                                bool _1980 = _1956.Proceed();
                                                                _1981 = _1980;
                                                            }
                                                            else
                                                            {
                                                                _1981 = false;
                                                            }
                                                            if (!(0u != uint(_1981)))
                                                            {
                                                                break;
                                                            }
                                                            // The title's stop (console 0x2108 counts, 0x22cc compares with the cap): as site 2's, from 0 again
                                                            // (0x20e4).
                                                            site23_count = site23_count + 1u;
                                                            if (!(walk_cap > site23_count))
                                                            {
                                                                _1956.Abort();
                                                                break;
                                                            }
                                                            uint _2035 = _1956.CandidateInstanceContributionToHitGroupIndex();
                                                            uint _2036 = _1956.CandidateGeometryIndex();
                                                            uint _2041 = (((_2036 << 8u) >> 8u) + (16777215u & _2035)) * 116u;
                                                            uint _2046 = asuint(asfloat(table_lists.Load<uint>((_1248 >> 2u) * 4 + 0)));
                                                            uint _2054 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2046, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                            uint _2055 = _2041 + _2054;
                                                            uint _2058 = min(_2046, 999999u);
                                                            uint _2065 = asuint(asfloat(heap_ByteAddressBuffer(_2058).Load<uint>((min(((_2055 < _2054) ? _2041 : _2055), 2147483584u) >> 2u) * 4 + 0)));
                                                            uint _2082;
                                                            if (0u == (4096u & _2065))
                                                            {
                                                                uint _2068 = 2048u & _2065;
                                                                bool _2069 = 0u == _2068;
                                                                uint _2079;
                                                                if (_2069)
                                                                {
                                                                    uint _2070 = 245760u & _2065;
                                                                    bool _2071 = 0u == _2070;
                                                                    uint _2808;
                                                                    if (_2071)
                                                                    {
                                                                        _2808 = _2071 ? ((_2071 && (0u == (_2071 ? (512u & _2065) : _2065))) ? 4294967295u : 0u) : _2070;
                                                                    }
                                                                    else
                                                                    {
                                                                        _2808 = 0u;
                                                                    }
                                                                    _2079 = _2808;
                                                                }
                                                                else
                                                                {
                                                                    _2079 = _2068;
                                                                }
                                                                _2082 = (!_2069) ? 0u : _2079;
                                                            }
                                                            else
                                                            {
                                                                _2082 = 0u;
                                                            }
                                                            if (_2082 == 4294967295u)
                                                            {
                                                                _1956.CommitNonOpaqueTriangleHit();
                                                            }
                                                        }
                                                        uint _2809;
                                                        uint _2811;
                                                        uint _2813;
                                                        uint _2815;
                                                        uint _2817;
                                                        uint _2819;
                                                        bool _2896;
                                                        {
                                                            bool _1989;
                                                            float _1990;
                                                            uint _1991;
                                                            if (_1975)
                                                            {
                                                                uint _1984 = _1956.CommittedStatus();
                                                                float _1986 = _1956.CommittedRayT();
                                                                uint _1987 = 0u;
                                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                                [branch] if (_1984 == 1u)
                                                                {
                                                                    _1987 = _1956.CommittedGeometryIndex();
                                                                }
                                                                _1989 = _1984 == 1u;
                                                                _1990 = _1986;
                                                                _1991 = _1987 << 8u;
                                                            }
                                                            else
                                                            {
                                                                _1989 = false;
                                                                _1990 = 0.0f;
                                                                _1991 = 0u;
                                                            }
                                                            _2809 = uint(_1989);
                                                            _2811 = _1939;
                                                            _2813 = _1989 ? asuint(_1990) : asuint(_1941);
                                                            _2815 = uint(_1952);
                                                            _2817 = uint(_1952 >> 32ull);
                                                            _2819 = _1989 ? _1991 : 0u;
                                                            _2896 = true;
                                                        }
                                                        _2810 = _2809;
                                                        _2812 = _2811;
                                                        _2814 = _2813;
                                                        _2816 = _2815;
                                                        _2818 = _2817;
                                                        _2820 = _2819;
                                                        _2875 = false;
                                                        _2897 = _2896;
                                                    }
                                                    else
                                                    {
                                                        _2810 = _1918;
                                                        _2812 = _1939;
                                                        _2814 = _1919;
                                                        _2816 = _1854;
                                                        _2818 = _1856;
                                                        _2820 = _1917;
                                                        _2875 = false;
                                                        _2897 = true;
                                                    }
                                                    _1996 = _2810;
                                                    _1997 = _2812;
                                                    _1998 = _2814;
                                                    _1999 = _2816;
                                                    _2000 = _2818;
                                                    _2001 = _2820;
                                                    _2876 = _2875;
                                                    _2768 = _2897;
                                                }
                                                else
                                                {
                                                    _1996 = _1918;
                                                    _1997 = 0u;
                                                    _1998 = _1919;
                                                    _1999 = _1854;
                                                    _2000 = _1856;
                                                    _2001 = _1917;
                                                    _2876 = false;
                                                    _2768 = true;
                                                }
                                                uint _2787;
                                                uint _2794;
                                                uint _2801;
                                                bool _2890;
                                                if (_2768)
                                                {
                                                    // The count of site 2 or 3 at the cap counts as a hit (0x29dc,
                                                    // 0x29f4) and makes the result the cap's (0x2a1c, 0x2a4c, 0x2ab4).
                                                    bool _2002 = walk_cap <= site23_count;
                                                    bool _2003 = 0u != _1996;
                                                    uint _2786;
                                                    uint _2793;
                                                    uint _2800;
                                                    if (_2002 ? false : (!_2003))
                                                    {
                                                        _2786 = 4294967295u;
                                                        _2793 = 3212836864u;
                                                        _2800 = 4294967295u;
                                                    }
                                                    else
                                                    {
                                                        uint _2023;
                                                        uint _2024;
                                                        if (_2002 || (_2003 ? (0u == _1996) : true))
                                                        {
                                                            _2023 = uint(uint64_t(_1996 >> 3u) << 6ull) + uint((uint64_t(_1999) | (uint64_t(_2000) << 32ull)) << 8ull);
                                                            _2024 = _2002 ? 1023u : 0u;
                                                        }
                                                        else
                                                        {
                                                            _2023 = _2001;
                                                            _2024 = _2001 >> 8u;
                                                        }
                                                        bool _2025 = _2002 ? false : _2003;
                                                        float _2027 = 9.9999997473787516355514526367188e-05f + asfloat(_1997);
                                                        float _2032 = asfloat(_2025 ? asuint(_2027) : _2023) + asfloat(_1998);
                                                        _2786 = _2024;
                                                        _2793 = _2025 ? asuint(_2032) : 3212836864u;
                                                        _2800 = 0u;
                                                    }
                                                    _2787 = _2786;
                                                    _2794 = _2793;
                                                    _2801 = _2800;
                                                    _2890 = true;
                                                }
                                                else
                                                {
                                                    _2787 = _158;
                                                    _2794 = _158;
                                                    _2801 = _158;
                                                    _2890 = false;
                                                }
                                                _2788 = _2787;
                                                _2795 = _2794;
                                                _2802 = _2801;
                                                _2877 = _2876;
                                                _2891 = _2890;
                                            }
                                            _2789 = _2788;
                                            _2796 = _2795;
                                            _2803 = _2802;
                                            _2878 = _2877;
                                            _2892 = _2891;
                                        }
                                        _2790 = _2789;
                                        _2797 = _2796;
                                        _2804 = _2803;
                                        _2879 = _2878;
                                        _2893 = _2892;
                                    }
                                    _2791 = _2790;
                                    _2798 = _2797;
                                    _2805 = _2804;
                                    _2880 = _2879;
                                    _2894 = _2893;
                                }
                                _2792 = _2791;
                                _2799 = _2798;
                                _2806 = _2805;
                                _2881 = _2880;
                                _2895 = _2894;
                            }
                            _2135 = _2792;
                            _2136 = _2799;
                            _2137 = _2806;
                            _2882 = _2881;
                            _2764 = _2895;
                        }
                        uint _2783;
                        if (_2764)
                        {
                            _2783 = ((1023u == _2135) || (4294967295u == _2137)) ? 3212836864u : _2136;
                        }
                        else
                        {
                            _2783 = _158;
                        }
                        _2784 = _2783;
                        _2758 = _2882;
                    }
                    else
                    {
                        _2784 = _158;
                        _2758 = _2872;
                    }
                    if (_2758)
                    {
                        return;
                    }
                    _2785 = _2784;
                }
                _2142 = _2785;
            }
            float _2143 = asfloat(_2142);
            bool _2144 = 0.0f < _2143;
            uint _2649;
            uint _2650;
            uint _2651;
            if (_2144)
            {
                uint _2149 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
                bool _2151 = (_2149 >> 31u) != 0u;
                uint _2155 = min((_2151 ? 606783u : _2149), 999999u);
                uint _2774;
                uint _2778;
                uint _2782;
                if (asuint(asfloat(heap_ByteAddressBuffer(_2155).Load<uint>((min(((_2151 ? (_2149 << 4u) : 0u) + 32u), 2147483584u) >> 2u) * 4 + 0))) == 0u)
                {
                    _2774 = 0u;
                    _2778 = 0u;
                    _2782 = 0u;
                }
                else
                {
                    float _2165 = mad(_2143, _757, _747);
                    float _2166 = mad(_2143, _767, _760);
                    float _2167 = mad(_2143, _773, _769);
                    uint _2172 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
                    bool _2174 = (_2172 >> 31u) != 0u;
                    uint _2178 = min((_2174 ? 606783u : _2172), 999999u);
                    uint _2182 = min(((_2174 ? (_2172 << 4u) : 0u) + 16u), 2147483584u) >> 2u;
                    float2 _2189 = asfloat(uint2(heap_ByteAddressBuffer(_2178).Load<uint>(_2182 * 4 + 0), heap_ByteAddressBuffer(_2178).Load<uint>((_2182 + 1u) * 4 + 0)));
                    float _2190 = _2189.x;
                    float _2191 = _2189.y;
                    float _2192 = _616 * _2165;
                    bool _2194 = _2165 == 0.0f;
                    float _2197 = _613 * _2165;
                    float _2201 = _614 * _2165;
                    float _2211 = _679 + mad(_658, _2167, mad(_637, _2166, ((_616 == 0.0f) || _2194) ? 0.0f : _2192));
                    uint _2212 = asuint(_2211);
                    float _2213 = _676 + mad(_655, _2167, mad(_634, _2166, ((_613 == 0.0f) || _2194) ? 0.0f : _2197));
                    float _2214 = _677 + mad(_656, _2167, mad(_635, _2166, ((_614 == 0.0f) || _2194) ? 0.0f : _2201));
                    float _2215 = 1.0f / _2211;
                    float _2216 = _2213 * _2215;
                    bool _2218 = _2215 == 0.0f;
                    float _2221 = _2214 * _2215;
                    float _2225 = mad(((_2213 == 0.0f) || _2218) ? 0.0f : _2216, 0.5f, 0.5f);
                    float _2226 = mad(((_2214 == 0.0f) || _2218) ? 0.0f : _2221, -0.5f, 0.5f);
                    float _2227 = _2190 * _2225;
                    float _2232 = _2191 * _2226;
                    float4 _2247 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_243 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(uint(int(((_2190 == 0.0f) || (_2225 == 0.0f)) ? 0.0f : _2227)), uint(int(((_2191 == 0.0f) || (_2226 == 0.0f)) ? 0.0f : _2232))), 0u));
                    float _2249 = _2247.x;
                    float _2250 = _2247.y;
                    float _2251 = _2247.z;
                    float _2252 = 255.0f * _2249;
                    float _2255 = 255.0f * _2250;
                    float _2258 = 255.0f * _2251;
                    uint _2265 = (uint((_2250 == 0.0f) ? 0.0f : _2255) << 8u) | uint((_2249 == 0.0f) ? 0.0f : _2252);
                    float _2273 = mad(0.0004884005174972116947174072265625f, float(4095u & _2265), -1.0f);
                    float _2275 = mad(0.0004884005174972116947174072265625f, float((((uint((_2251 == 0.0f) ? 0.0f : _2258) << 16u) | _2265) >> 12u) & 4095u), -1.0f);
                    float _2277 = 1.0f - abs(_2273);
                    float _2280 = _2277 - abs(_2275);
                    float _2281 = (-0.0f) - _2280;
                    float _2287 = clamp(((asuint(_2281) & 2147483647u) == 0u) ? _2281 : max(_2281, _2281), 0.0f, 1.0f);
                    float _2288 = (-0.0f) - _2287;
                    float _2291 = ((0.0f <= _2275) ? _2288 : _2287) + _2275;
                    float _2293 = ((0.0f <= _2273) ? _2288 : _2287) + _2273;
                    float _2294 = _2291 * _2291;
                    bool _2295 = _2291 == 0.0f;
                    float _2299 = rsqrt(mad(_2280, _2280, mad(_2293, _2293, _2295 ? 0.0f : _2294)));
                    float _2300 = _2291 * _2299;
                    bool _2301 = _2299 == 0.0f;
                    float _2303 = (_2295 || _2301) ? 0.0f : _2300;
                    float _2304 = _2293 * _2299;
                    float _2308 = _2303 * _767;
                    float _2313 = _2299 * _2280;
                    float _2317 = (-0.0f) - _757;
                    float _2318 = (-0.0f) - (((_2303 == 0.0f) || (_767 == 0.0f)) ? 0.0f : _2308);
                    float _2320 = (-0.0f) - ((_2301 || (_2280 == 0.0f)) ? 0.0f : _2313);
                    uint _2773;
                    uint _2777;
                    uint _2781;
                    if (0.0f < mad(_2320, _773, mad(((_2293 == 0.0f) || _2301) ? 0.0f : _2304, _2317, _2318)))
                    {
                        float4 _2337 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_129 + 2080u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).SampleLevel(_45, float2(_2225, _2226), 0.0f);
                        uint _2345 = asuint(asfloat(table_lists.Load<uint>((_222 >> 2u) * 4 + 0)));
                        uint _2346 = min(_2345, 999999u);
                        uint _2355 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2345, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2356 = 76u + _2355;
                        uint _2364 = 80u + _2355;
                        float _2372 = mad(asfloat(heap_ByteAddressBuffer(_2346).Load<uint>((min(((_2356 < _2355) ? 76u : _2356), 2147483584u) >> 2u) * 4 + 0)), _2337.x, _2225);
                        float _2373 = mad(asfloat(heap_ByteAddressBuffer(_2346).Load<uint>((min(((_2364 < _2355) ? 80u : _2364), 2147483584u) >> 2u) * 4 + 0)), _2337.y, _2226);
                        bool _2374 = 1.0f >= _2372;
                        bool _2375 = 1.0f >= _2373;
                        uint _2430;
                        if (_2374 ? (!_2375) : true)
                        {
                            _2430 = 0u;
                        }
                        else
                        {
                            float4 _2393 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_129 + 3392u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).GatherRed(_45, float2(_2225, _2226));
                            float _2394 = _2393.x;
                            float _2396 = _2393.y;
                            float _2398 = _2393.z;
                            float _2400 = _2393.w;
                            uint _2405 = asuint(_2394) | asuint(_2396);
                            float _2409 = ((_2405 & 2147483647u) == 0u) ? asfloat(_2405) : min(_2394, _2396);
                            uint _2412 = asuint(_2409) | asuint(_2398);
                            float _2416 = ((_2412 & 2147483647u) == 0u) ? asfloat(_2412) : min(_2409, _2398);
                            uint _2419 = asuint(_2416) | asuint(_2400);
                            _2430 = (_2374 && (_2375 && ((0.0f <= _2372) && ((0.0f <= _2373) && (0.0f < (((_2419 & 2147483647u) == 0u) ? asfloat(_2419) : min(_2416, _2400))))))) ? 4294967295u : 0u;
                        }
                        uint _2772;
                        uint _2776;
                        uint _2780;
                        if (4294967295u == _2430)
                        {
                            float4 _2447 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_79 + 96u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).GatherRed(_45, float2(_2372, _2373));
                            uint _2459 = asuint(asfloat(table_lists.Load<uint>((_91 >> 2u) * 4 + 0)));
                            bool _2461 = (_2459 >> 31u) != 0u;
                            uint _2465 = min((_2461 ? 606783u : _2459), 999999u);
                            uint _2476 = 2147483647u & asuint(_2447.x);
                            uint _2477 = 2147483647u & asuint(_2447.y);
                            uint _2478 = 2147483647u & asuint(_2447.z);
                            float _2488 = (((_2476 | _2477) & 2147483647u) == 0u) ? asfloat(_2476 & _2477) : max(asfloat(_2476), asfloat(_2477));
                            uint _2490 = asuint(_2488);
                            float _2496 = (((_2490 | _2478) & 2147483647u) == 0u) ? asfloat(_2490 & _2478) : max(_2488, asfloat(_2478));
                            uint _2497 = asuint(_2496);
                            float _2498 = abs(_2447.w);
                            uint _2500 = asuint(_2498);
                            float _2507 = ((((_2497 | _2500) & 2147483647u) == 0u) ? asfloat(_2497 & _2500) : max(_2496, _2498)) - _2211;
                            float _2517 = asfloat(uint4(_158, _158, _158, heap_ByteAddressBuffer(_2465).Load<uint>(((min(((_2461 ? (_2459 << 4u) : 0u) + 256u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w + _2507;
                            float _2518 = 1.0f / ((((925353388u | _2212) & 2147483647u) == 0u) ? asfloat(925353388u & _2212) : max(9.9999997473787516355514526367188e-06f, _2211));
                            float _2519 = abs(_2507);
                            float _2520 = _2519 * _2518;
                            bool _2522 = _2518 == 0.0f;
                            float _2524 = ((_2519 == 0.0f) || _2522) ? 0.0f : _2520;
                            float _2526 = abs(_2517);
                            float _2527 = _2526 * _2518;
                            float _2530 = ((_2526 == 0.0f) || _2522) ? 0.0f : _2527;
                            uint _2533 = asuint(_2524) | asuint(_2530);
                            float _2537 = ((_2533 & 2147483647u) == 0u) ? asfloat(_2533) : min(_2524, _2530);
                            float _2538 = 8.0f * _2537;
                            uint _2771;
                            uint _2775;
                            uint _2779;
                            if (0.5f > clamp((_2537 == 0.0f) ? 0.0f : _2538, 0.0f, 1.0f))
                            {
                                float4 _2559 = heap_Texture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_79 + 192u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).SampleLevel(_46, float2(_2372, _2373), 0.0f);
                                float _2561 = _2559.x;
                                float _2562 = _2559.y;
                                float _2563 = _2559.z;
                                uint _2573 = asuint(asfloat(table_lists.Load<uint>((min((((_129 + 736u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2574 = min(_2573, 999999u);
                                uint _2583 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2573, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2593 = asuint(asfloat(table_lists.Load<uint>((min((((_129 + 1216u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _2594 = min(_2593, 999999u);
                                uint _2604 = 4u + _2583;
                                float _2611 = asfloat(heap_ByteAddressBuffer(_2574).Load<uint>((min(((_2604 < _2583) ? 4u : _2604), 2147483584u) >> 2u) * 4 + 0));
                                float _2616 = asfloat(heap_ByteAddressBuffer(_2594).Load<uint>((min(asuint(asfloat(view_shifts.Load<uint>((min((min(_2593, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 2147483584u) >> 2u) * 4 + 0));
                                float _2617 = _2616 * _2561;
                                bool _2618 = _2616 == 0.0f;
                                float _2621 = (_2618 || (_2561 == 0.0f)) ? 0.0f : _2617;
                                float _2622 = _2616 * _2562;
                                float _2625 = (_2618 || (_2562 == 0.0f)) ? 0.0f : _2622;
                                float _2626 = _2616 * _2563;
                                float _2629 = (_2618 || (_2563 == 0.0f)) ? 0.0f : _2626;
                                float _2630 = _2611 * _2621;
                                bool _2631 = _2611 == 0.0f;
                                float _2636 = _2611 * _2625;
                                float _2641 = _2611 * _2629;
                                _2771 = asuint((_2631 || (_2621 == 0.0f)) ? 0.0f : _2630);
                                _2775 = asuint((_2631 || (_2625 == 0.0f)) ? 0.0f : _2636);
                                _2779 = asuint((_2631 || (_2629 == 0.0f)) ? 0.0f : _2641);
                            }
                            else
                            {
                                _2771 = 0u;
                                _2775 = 0u;
                                _2779 = 0u;
                            }
                            _2772 = _2771;
                            _2776 = _2775;
                            _2780 = _2779;
                        }
                        else
                        {
                            _2772 = 0u;
                            _2776 = 0u;
                            _2780 = 0u;
                        }
                        _2773 = _2772;
                        _2777 = _2776;
                        _2781 = _2780;
                    }
                    else
                    {
                        _2773 = 0u;
                        _2777 = 0u;
                        _2781 = 0u;
                    }
                    _2774 = _2773;
                    _2778 = _2777;
                    _2782 = _2781;
                }
                _2649 = _2774;
                _2650 = _2778;
                _2651 = _2782;
            }
            else
            {
                _2649 = 0u;
                _2650 = 0u;
                _2651 = 0u;
            }
            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_189 >> 2u) * 4 + 0))), 999999u))[uint2(_81, _84)] = asfloat(_2144 ? asuint(_498) : 0u).xxxx;
            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_79 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[uint2(_81, _84)] = float4(mad(_566, 0.5f, 0.5f), mad(_558, 0.5f, 0.5f), mad(_553, 0.5f, 0.5f), 0.0f);
            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_79 + 256u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[uint2(_81, _84)] = float4(asfloat(_2649), asfloat(_2650), asfloat(_2651), 0.0f);
        }
        if (!_216)
        {
            heap_RWTexture2D_float4(min(asuint(asfloat(table_lists.Load<uint>((_189 >> 2u) * 4 + 0))), 999999u))[uint2(_81, _84)] = 0.0f.xxxx;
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
