// 3d121c93c7f9a057, compute: GatherAlphaVBuffer.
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
// 3d121c93c7f9a057.compute.views (view 0 at t248 space1, table at root parameter 1 dword 24). Every name is
// a number of the decompile. Each TraceRayInline is marked with its site.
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
// - Site 1: the count past 0xfffe, a constant of the code, ends the walk (0x6dc-0x6e4) with the cap flag v43
//   (site1_cap) all ones. The code after X takes the flag as a hit and gives the ray the nearest back face's result
//   (0x1044-0x10b0).
// - Site 2: the count reaching 0xffffffff, a constant of the code, ends the walk (0x2214 counts, 0x221c compares);
//   nothing after X reads the count.
//
// The reading of the sites:
//
// # Query sites: 3d121c93c7f9a057 (GatherAlphaVBuffer) [V unless marked]
// Offsets are the console program's. Branch targets are offset + 4 + 4 · simm16. Wave32, 64-bit form,
// two node tests, two sites. 36f04a4ed0ad1d9b's sites 2 and 4, both
// against 36f0's second view; the far structure's sites are absent, so no pair. Each item below was read at this
// program's addresses. Per thread a ray from a cell of the view's grid along one of 16 directions, t max a constant
// (10000 when negative) [I: the grid and directions].
//
// ## Views
// - Table at s[6:7], +0x60: `s_load_dwordx4 s[28:31]` at 0xd4; both sites.
//
// ## The sites
//
// | Site 1 | |
// |---|---|
// | E, X | 0x520, 0x1000 |
// | Node test | 0x788 |
// | Ray | t max v7; origin v28, v31, v34; direction v27, v30, v32 |
// | View, root | view load 0xd4; root 0x468 |
// | Flags | FORCE_NON_OPAQUE |
// | Mask | 0x48 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 18 Hit, 13 Instance, 7 CommittedTOrEntry, 17 HitKind, 6 BaryI, 5 BaryJ, 43 Zero |
// | Field loads after X | 0x1098 Contribution, 0x10d8 Base, 0x1108 Geometry, 0x1150 Base, 0x1180 Geometry, 0x11d0 InstanceIndex, 0x11f0 Base, 0x1238 Primitive |
// | Body | C 0xb54, J 0xe8c, decision v59, Commit::Eq(u32::MAX); candidates 41 T, 52 HitKind, 12 Hit, 26 Instance; loads 0xb8c Contribution, 0xbb8 Base, 0xbe8 Geometry, 0xcec InstanceId, 0xd6c Base, 0xdb8 Primitive, 0xe24 InstanceId |
//
// - The cell's ray. Entered from 0x510; the head 0x518 (puts EXEC back) only by the back edge from 0xffc (0x514
//   reached by nothing); X 0x1000 puts back the EXEC saved before the walk.
// - Mask: instance +48 against 0x48000000 (0x8cc). Cull multiplier 0 (0xa40); opacity bits the constant 2 (0xa44):
//   force non-opaque. t test 0 <= t < t max (0xad4, 0xae4).
// - Committed: triangle v18, instance v13 (0 before the walk), t v7, hit kind v17, I v6, J v5 (0 before the walk);
//   v43 all ones on the iteration cap.
// - Body: a record of a title buffer at the candidate's contribution plus geometry index decides by its flag bits and
//   the face; it keeps the nearest t of some rejected classes for the code after X.
//
// | Site 2 | |
// |---|---|
// | E, X | 0x2058, 0x2948 |
// | Node test | 0x22b8 |
// | Ray | t max v4; origin v25, v26, v28; direction v20, v9, v27 |
// | View, root | view load 0xd4; root 0x1fcc |
// | Flags | CULL_BACK_FACING_TRIANGLES |
// | Mask | 0x58 |
// | t min | Tmin::Const(0.0) |
// | Outputs | 21 Hit, 4 CommittedTOrEntry |
// | Field loads after X | none |
// | Body | C 0x2640, J 0x27f4, decision v47, Commit::Eq(u32::MAX); candidates 36 T, 8 Hit, 19 Instance; loads 0x2674 Contribution, 0x26a0 Base, 0x26d0 Geometry, 0x276c InstanceId |
//
// - Straight up from the cell: direction (0, 0, 1) (v20 the x, v9 the y, v27 the z of the ray registers). Entered
//   from 0x2048; the head 0x2050 only by the back edge from 0x2944 (0x204c reached by nothing); X 0x2948.
// - Mask: +48 against 0x58000000 (0x2404). Cull multiplier 1 (0x2558): back faces culled. Opacity bits the instance's
//   flags (0x2550), decided with the triangle's opaque bit (0x262c, 0x2638): the D3D12 behaviour, no opacity flag.
//   t min 0 (0x25ec).
// - Committed: triangle v21 (0 before the walk), t v4. Body 0x2640-0x27f4 reads the candidate instance's +52, +60,
//   +48 and its triangle's +48.
//
// ## After X
// - Site 1: the committed instance's +52, +60 (three times), +112 and the triangle's +48 (twice) and +52 or +56, with
//   hit kind and barycentrics [I: the hit's alpha material for the cell].
// - Site 2: whether a triangle was committed and its t; no structure memory is read.

static uint _400;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
ByteAddressBuffer view_strides : register(t255, space1);
cbuffer _56_58 : register(b0, space0)
{
    float4 _58_m0[4] : packoffset(c0);
};

// The host top level of structure view 0 (table at root parameter 1, dword 24; sites 1, 2).
uniform RaytracingAccelerationStructure _48 : register(t248, space1);
SamplerState _61 : register(s0, space0);

// The views the code takes from the view heap by index, typed as the translation's handles.
Buffer<float4> heap_Buffer_float4(uint i) { Buffer<float4> r = ResourceDescriptorHeap[i]; return r; }
ByteAddressBuffer heap_ByteAddressBuffer(uint i) { ByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWBuffer<float4> heap_RWBuffer_float4(uint i) { RWBuffer<float4> r = ResourceDescriptorHeap[i]; return r; }
RWByteAddressBuffer heap_RWByteAddressBuffer(uint i) { RWByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWTexture3D<float4> heap_RWTexture3D_float4(uint i) { RWTexture3D<float4> r = ResourceDescriptorHeap[i]; return r; }
Texture1D<float4> heap_Texture1D_float4(uint i) { Texture1D<float4> r = ResourceDescriptorHeap[i]; return r; }
Texture2D<float4> heap_Texture2D_float4(uint i) { Texture2D<float4> r = ResourceDescriptorHeap[i]; return r; }

static uint3 gl_WorkGroupID;
static uint gl_LocalInvocationIndex;
struct SPIRV_Cross_Input
{
    uint3 gl_WorkGroupID : SV_GroupID;
    uint gl_LocalInvocationIndex : SV_GroupIndex;
};

groupshared uint _65[512];
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _736;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _2265;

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
    uint _83 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint4 _94 = asuint(_58_m0[1u]);
    uint _95 = _94.y;
    uint _115 = ((gl_WorkGroupID.x + asuint(_58_m0[3u]).x) << 5u) + (((_83 & 4294967264u) + WaveGetLaneIndex()) % 32u);
    uint _124 = _94.x;
    if (asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min(((_95 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(21u, 134217727u)).x) > _115)
    {
        uint _143 = min((((_124 + 640u) >> 5u) << 2u), 2147483584u);
        uint _148 = asuint(asfloat(table_lists.Load<uint>((_143 >> 2u) * 4 + 0)));
        uint _149 = min(_148, 999999u);
        uint _160 = asuint(asfloat(view_shifts.Load<uint>((min((min(_148, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
        uint _164 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(_115, 134217727u)).x);
        uint _165 = 1004u + _160;
        uint _174 = asuint(asfloat(heap_ByteAddressBuffer(_149).Load<uint>((min(((_165 < _160) ? 1004u : _165), 2147483584u) >> 2u) * 4 + 0)));
        uint _175 = 1008u + _160;
        uint _184 = asuint(asfloat(heap_ByteAddressBuffer(_149).Load<uint>((min(((_175 < _160) ? 1008u : _175), 2147483584u) >> 2u) * 4 + 0)));
        uint _185 = 1012u + _160;
        uint _194 = asuint(asfloat(heap_ByteAddressBuffer(_149).Load<uint>((min(((_185 < _160) ? 1012u : _185), 2147483584u) >> 2u) * 4 + 0)));
        uint _195 = 1023u & _164;
        uint _199 = (_164 >> 10u) & 1023u;
        uint _200 = _164 >> 20u;
        uint _202 = _200 & 1023u;
        if (!((_174 <= _195) || ((_184 <= _199) || (_194 <= _202))))
        {
            uint _217 = asuint(asfloat(table_lists.Load<uint>((min((((_95 + 128u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _218 = min(_217, 999999u);
            uint _227 = asuint(asfloat(view_shifts.Load<uint>((min((min(_217, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _232 = asuint(asfloat(table_lists.Load<uint>((_143 >> 2u) * 4 + 0)));
            uint _233 = min(_232, 999999u);
            uint _242 = asuint(asfloat(view_shifts.Load<uint>((min((min(_232, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _243 = 1016u + _242;
            float _251 = asfloat(heap_ByteAddressBuffer(_233).Load<uint>((min(((_243 < _242) ? 1016u : _243), 2147483584u) >> 2u) * 4 + 0));
            uint _252 = 1020u + _242;
            float _260 = asfloat(heap_ByteAddressBuffer(_233).Load<uint>((min(((_252 < _242) ? 1020u : _252), 2147483584u) >> 2u) * 4 + 0));
            float _269 = 0.5f + float(_202);
            float _271 = float(_199);
            float _272 = 1.0f / float(_184);
            float _274 = float(_195);
            float _275 = 1.0f / float(_174);
            float _277 = 0.5f + _271;
            float _279 = 0.5f + _274;
            float _280 = _277 * _272;
            uint _286 = 28u + _227;
            uint _295 = 32u + _227;
            uint _303 = 36u + _227;
            uint _312 = 40u + _227;
            uint _321 = 16u + _227;
            uint _330 = 20u + _227;
            uint _338 = 24u + _227;
            uint _347 = 44u + _227;
            uint _356 = 48u + _227;
            float _365 = _260 * _269;
            float _370 = _279 * _275;
            float _375 = mad(((_277 == 0.0f) || (_272 == 0.0f)) ? 0.0f : _280, -2.0f, 1.0f);
            uint _381 = min((((_95 + 416u) >> 5u) << 2u), 2147483584u);
            uint _386 = asuint(asfloat(table_lists.Load<uint>((_381 >> 2u) * 4 + 0)));
            bool _389 = (_386 >> 31u) != 0u;
            uint _394 = min((_389 ? 606783u : _386), 999999u);
            float3 _406 = asfloat(uint3(_400, _400, heap_ByteAddressBuffer(_394).Load<uint>(((min(((_389 ? (_386 << 4u) : 0u) + 64u), 2147483584u) >> 2u) + 2u) * 4 + 0)));
            float _407 = _406.z;
            float _410 = mad(((_279 == 0.0f) || (_275 == 0.0f)) ? 0.0f : _370, 2.0f, -1.0f);
            float _413 = (-1.0f) + exp2(((_260 == 0.0f) || (_269 == 0.0f)) ? 0.0f : _365);
            float _417 = _251 * _413;
            float _421 = ((_251 == 0.0f) || (_413 == 0.0f)) ? 0.0f : _417;
            float _422 = mad(asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_286 < _227) ? 28u : _286), 2147483584u) >> 2u) * 4 + 0)), _410, mad(_375, asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_295 < _227) ? 32u : _295), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_303 < _227) ? 36u : _303), 2147483584u) >> 2u) * 4 + 0))));
            float _423 = mad(asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_321 < _227) ? 16u : _321), 2147483584u) >> 2u) * 4 + 0)), _410, mad(_375, asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_330 < _227) ? 20u : _330), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_338 < _227) ? 24u : _338), 2147483584u) >> 2u) * 4 + 0))));
            uint _427 = min((((_124 + 416u) >> 5u) << 2u), 2147483584u);
            float _428 = mad(asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_312 < _227) ? 40u : _312), 2147483584u) >> 2u) * 4 + 0)), _410, mad(_375, asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_347 < _227) ? 44u : _347), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_218).Load<uint>((min(((_356 < _227) ? 48u : _356), 2147483584u) >> 2u) * 4 + 0))));
            float _429 = _421 * _422;
            bool _430 = _421 == 0.0f;
            float _433 = (_430 || (_422 == 0.0f)) ? 0.0f : _429;
            uint _434 = asuint(_433);
            float _435 = _421 * _423;
            float _438 = (_430 || (_423 == 0.0f)) ? 0.0f : _435;
            uint _439 = asuint(_438);
            float _441 = _421 * _428;
            float _444 = (_430 || (_428 == 0.0f)) ? 0.0f : _441;
            uint _445 = asuint(_444);
            uint _448 = (_434 >> 23u) & 255u;
            bool _454 = _448 == 255u;
            bool _455 = (_434 & 8388607u) == 0u;
            uint _464 = _454 ? 9u : ((_448 == 0u) ? (_455 ? 6u : 7u) : 8u);
            uint _473 = ((!_455) && _454) ? uint((_434 & 4194304u) != 0u) : (((_434 >> 31u) != 0u) ? (11u - _464) : _464);
            uint _478 = (_439 >> 23u) & 255u;
            bool _482 = _478 == 255u;
            bool _483 = (_439 & 8388607u) == 0u;
            uint _488 = _482 ? 9u : ((_478 == 0u) ? (_483 ? 6u : 7u) : 8u);
            uint _495 = ((!_483) && _482) ? uint((_439 & 4194304u) != 0u) : (((_439 >> 31u) != 0u) ? (11u - _488) : _488);
            uint _501 = (_445 >> 23u) & 255u;
            bool _505 = _501 == 255u;
            bool _506 = (_445 & 8388607u) == 0u;
            uint _511 = _505 ? 9u : ((_501 == 0u) ? (_506 ? 6u : 7u) : 8u);
            uint _518 = ((!_506) && _505) ? uint((_445 & 4194304u) != 0u) : (((_445 >> 31u) != 0u) ? (11u - _511) : _511);
            uint _523 = ((_194 * _199) + _202) + ((_194 * _195) * _184);
            uint _524 = (_407 >= 0.0f) ? asuint(_407) : 1176256512u;
            bool _527 = (((3u >> _473) & 1u) != 0u) || ((((3u >> _495) & 1u) != 0u) || (((3u >> _518) & 1u) != 0u));
            uint _1094;
            uint _1095;
            uint _1096;
            uint _1097;
            uint _1098;
            uint _1099;
            uint _1100;
            uint _1101;
            uint _1102;
            uint _1103;
            uint _1104;
            uint _1105;
            uint _1106;
            uint _1107;
            uint _1108;
            bool _2655;
            bool _2766;
            if (_527)
            {
                _1094 = 0u;
                _1095 = 0u;
                _1096 = 3212836864u;
                _1097 = 31u;
                _1098 = 0u;
                _1099 = 4294967295u;
                _1100 = 4294967295u;
                _1101 = 0u;
                _1102 = 0u;
                _1103 = 4294836224u;
                _1104 = 0u;
                _1105 = 4294967295u;
                _1106 = 0u;
                _1107 = 0u;
                _1108 = 0u;
                _2766 = false;
                _2655 = true;
            }
            else
            {
                uint _2682;
                uint _2686;
                uint _2690;
                uint _2694;
                uint _2698;
                uint _2702;
                uint _2706;
                uint _2710;
                uint _2714;
                uint _2718;
                uint _2722;
                uint _2726;
                uint _2730;
                uint _2734;
                uint _2738;
                bool _2765;
                bool _2773;
                if ((((516u >> _473) & 1u) != 0u) || ((((516u >> _495) & 1u) != 0u) || (((516u >> _518) & 1u) != 0u)))
                {
                    _2682 = 0u;
                    _2686 = 0u;
                    _2690 = 3212836864u;
                    _2694 = 31u;
                    _2698 = 0u;
                    _2702 = 4294967295u;
                    _2706 = 4294967295u;
                    _2710 = 0u;
                    _2714 = 0u;
                    _2718 = 4294836224u;
                    _2722 = 0u;
                    _2726 = 4294967295u;
                    _2730 = 0u;
                    _2734 = 0u;
                    _2738 = 0u;
                    _2765 = false;
                    _2773 = true;
                }
                else
                {
                    uint _544 = asuint(asfloat(table_lists.Load<uint>((_381 >> 2u) * 4 + 0)));
                    bool _546 = (_544 >> 31u) != 0u;
                    uint _550 = min((_546 ? 606783u : _544), 999999u);
                    float _567 = float((63u & (asuint(asfloat(uint3(_400, _400, heap_ByteAddressBuffer(_550).Load<uint>(((min(((_546 ? (_544 << 4u) : 0u) + 80u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z) + _200)) & 255u);
                    float _568 = mad(5.588237762451171875f, _567, _271);
                    float _571 = 0.005837149918079376220703125f * _568;
                    float _577 = frac(mad(0.067110560834407806396484375f, mad(5.588237762451171875f, _567, _274), (_568 == 0.0f) ? 0.0f : _571));
                    float _579 = (_577 >= 1.0f) ? 0.999999940395355224609375f : _577;
                    float _581 = 52.98291778564453125f * _579;
                    float _585 = frac((_579 == 0.0f) ? 0.0f : _581);
                    float _587 = (_585 >= 1.0f) ? 0.999999940395355224609375f : _585;
                    float _588 = 16.0f * _587;
                    uint _592 = uint((_587 == 0.0f) ? 0.0f : _588);
                    float _595 = float(reversebits(_592));
                    float _596 = 0.5f + float(_592);
                    float _597 = 2.3283064365386962890625e-10f * _595;
                    float _601 = mad(-0.125f, _596, 1.0f);
                    uint _603 = asuint(_601);
                    float _605 = (-0.0f) - _601;
                    float _607 = mad(_605, _601, 1.0f);
                    uint _610 = (_603 >> 23u) & 255u;
                    bool _614 = _610 == 255u;
                    bool _615 = (_603 & 8388607u) == 0u;
                    uint _620 = _614 ? 9u : ((_610 == 0u) ? (_615 ? 6u : 7u) : 8u);
                    uint _627 = ((!_615) && _614) ? uint((_603 & 4194304u) != 0u) : (((_603 >> 31u) != 0u) ? (11u - _620) : _620);
                    float _631 = (-0.0f) - trunc((_595 == 0.0f) ? 0.0f : _597);
                    float _632 = mad(2.3283064365386962890625e-10f, _595, _631);
                    float _639 = _632 - round(_632);
                    float _641 = (_632 == 0.0f) ? _632 : _639;
                    float _642 = _641 * 6.283185482025146484375f;
                    float _645 = abs(_641);
                    float _647 = (_645 == 0.5f) ? 0.0f : sin(_642);
                    float _648 = sqrt(((asuint(_607) & 2147483647u) == 0u) ? 0.0f : max(0.0f, _607));
                    float _652 = (_645 == 0.25f) ? 0.0f : cos(_642);
                    float _653 = _647 * _648;
                    bool _655 = _648 == 0.0f;
                    float _657 = ((_647 == 0.0f) || _655) ? 0.0f : _653;
                    uint _658 = asuint(_657);
                    float _659 = _652 * _648;
                    float _662 = ((_652 == 0.0f) || _655) ? 0.0f : _659;
                    uint _663 = asuint(_662);
                    uint _665 = (_658 >> 23u) & 255u;
                    bool _669 = _665 == 255u;
                    bool _670 = (_658 & 8388607u) == 0u;
                    uint _675 = _669 ? 9u : ((_665 == 0u) ? (_670 ? 6u : 7u) : 8u);
                    uint _682 = ((!_670) && _669) ? uint((_658 & 4194304u) != 0u) : (((_658 >> 31u) != 0u) ? (11u - _675) : _675);
                    uint _687 = (_663 >> 23u) & 255u;
                    bool _691 = _687 == 255u;
                    bool _692 = (_663 & 8388607u) == 0u;
                    uint _697 = _691 ? 9u : ((_687 == 0u) ? (_692 ? 6u : 7u) : 8u);
                    uint _704 = ((!_692) && _691) ? uint((_663 & 4194304u) != 0u) : (((_663 >> 31u) != 0u) ? (11u - _697) : _697);
                    uint _2681;
                    uint _2685;
                    uint _2689;
                    uint _2693;
                    uint _2697;
                    uint _2701;
                    uint _2705;
                    uint _2709;
                    uint _2713;
                    uint _2717;
                    uint _2721;
                    uint _2725;
                    uint _2729;
                    uint _2733;
                    uint _2737;
                    bool _2764;
                    bool _2772;
                    if ((((3u >> _627) & 1u) != 0u) || ((((3u >> _682) & 1u) != 0u) || (((3u >> _704) & 1u) != 0u)))
                    {
                        _2681 = 0u;
                        _2685 = 0u;
                        _2689 = 3212836864u;
                        _2693 = 31u;
                        _2697 = 0u;
                        _2701 = 4294967295u;
                        _2705 = 4294967295u;
                        _2709 = 0u;
                        _2713 = 0u;
                        _2717 = 4294836224u;
                        _2721 = 0u;
                        _2725 = 4294967295u;
                        _2729 = 0u;
                        _2733 = 0u;
                        _2737 = 0u;
                        _2764 = false;
                        _2772 = true;
                    }
                    else
                    {
                        uint _2680;
                        uint _2684;
                        uint _2688;
                        uint _2692;
                        uint _2696;
                        uint _2700;
                        uint _2704;
                        uint _2708;
                        uint _2712;
                        uint _2716;
                        uint _2720;
                        uint _2724;
                        uint _2728;
                        uint _2732;
                        uint _2736;
                        bool _2763;
                        bool _2771;
                        if ((((516u >> _682) & 1u) != 0u) || ((((516u >> _704) & 1u) != 0u) || (((516u >> _627) & 1u) != 0u)))
                        {
                            _2680 = 0u;
                            _2684 = 0u;
                            _2688 = 3212836864u;
                            _2692 = 31u;
                            _2696 = 0u;
                            _2700 = 4294967295u;
                            _2704 = 4294967295u;
                            _2708 = 0u;
                            _2712 = 0u;
                            _2716 = 4294836224u;
                            _2720 = 0u;
                            _2724 = 4294967295u;
                            _2728 = 0u;
                            _2732 = 0u;
                            _2736 = 0u;
                            _2763 = false;
                            _2771 = true;
                        }
                        else
                        {
                            _65[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                            float _733 = asfloat(_524);
                            bool _767 = ((((((0.0f <= _733) && (!(isnan(_438) || isnan(_438)))) && (!(isnan(_433) || isnan(_433)))) && (!(isnan(_444) || isnan(_444)))) && (!(isnan(_662) || isnan(_662)))) && (!(isnan(_657) || isnan(_657)))) && (!(isnan(_601) || isnan(_601)));
                            if (_767)
                            {
                                RayDesc _4ident = {float3(_438, _433, _444), 0.0f, float3(_662, _657, _601), _733};
                                // Site 1 (console entry 0x520): structure view 0, flags RAY_FLAG_FORCE_NON_OPAQUE, mask 0x48; its candidate body runs in the Proceed() loop.
                                _736.TraceRayInline(_48, 2u, 72u, _4ident);
                            }
                            uint _773;
                            uint _775;
                            uint _777;
                            uint _779;
                            uint _781;
                            uint _783;
                            uint _785;
                            uint _787;
                            _773 = 1176256512u;
                            _775 = 1176256512u;
                            _777 = 1176256512u;
                            _779 = 0u;
                            _781 = 1176256512u;
                            _783 = 1176256512u;
                            _785 = 0u;
                            _787 = 31u;
                            uint _782;
                            uint _774;
                            uint _776;
                            uint _778;
                            uint _780;
                            uint _784;
                            uint _786;
                            uint _788;
                            uint _790;
                            uint site1_count = 0u;
                            uint site1_cap = 0u;
                            uint _789 = 0u;
                            for (;;)
                            {
                                bool _792;
                                if (_767)
                                {
                                    bool _791 = _736.Proceed();
                                    _792 = _791;
                                }
                                else
                                {
                                    _792 = false;
                                }
                                if (!(0u != uint(_792)))
                                {
                                    break;
                                }
                                // The title's stop (console 0x6dc-0x6e4): the count past 0xfffe ends the walk with the
                                // cap flag all ones.
                                site1_count = site1_count + 1u;
                                if (site1_count > 65534u)
                                {
                                    _736.Abort();
                                    site1_cap = 4294967295u;
                                    break;
                                }
                                float _929 = _736.CandidateTriangleRayT();
                                bool _930 = _736.CandidateTriangleFrontFace();
                                uint _931 = asuint(_929);
                                uint _933 = _736.CandidateInstanceID();
                                uint _934 = _736.CandidateInstanceContributionToHitGroupIndex();
                                uint _935 = _736.CandidateGeometryIndex();
                                uint _937 = _736.CandidatePrimitiveIndex();
                                uint _940 = ((_935 << 8u) >> 8u) + (16777215u & _934);
                                uint _941 = _940 * 116u;
                                uint _947 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                uint _955 = asuint(asfloat(view_shifts.Load<uint>((min((min(_947, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _956 = _941 + _955;
                                uint _959 = min(_947, 999999u);
                                uint _966 = asuint(asfloat(heap_ByteAddressBuffer(_959).Load<uint>((min(((_956 < _955) ? _941 : _956), 2147483584u) >> 2u) * 4 + 0)));
                                bool _969 = 0u == (4096u & _966);
                                uint _1081;
                                if (_969)
                                {
                                    uint _970 = 2048u & _966;
                                    bool _972 = 0u == _970;
                                    uint _1061;
                                    uint _1062;
                                    uint _1063;
                                    uint _1064;
                                    uint _1065;
                                    uint _1066;
                                    if (_972)
                                    {
                                        uint _973 = 245760u & _966;
                                        bool _975 = 0u == _973;
                                        uint _1035;
                                        uint _1036;
                                        uint _1037;
                                        uint _1038;
                                        uint _1039;
                                        uint _1040;
                                        if (_975)
                                        {
                                            uint _976 = _941 + 4u;
                                            uint _981 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                            uint _989 = asuint(asfloat(view_shifts.Load<uint>((min((min(_981, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _990 = _976 + _989;
                                            uint _993 = min(_981, 999999u);
                                            bool _1004 = 254u == (_930 ? 254u : 255u);
                                            bool _1007 = 1u == (1u & (_966 >> 9u));
                                            bool _1008 = 1u == (1u & (_966 >> 8u));
                                            uint _1014 = (_1004 || (_1008 || (0u != ((asuint(asfloat(heap_ByteAddressBuffer(_993).Load<uint>((min(((_990 < _989) ? _976 : _990), 2147483584u) >> 2u) * 4 + 0))) & 4u) | (512u & _966))))) ? 1176256512u : _931;
                                            uint _1020 = _775 | _1014;
                                            uint _1029;
                                            uint _1030;
                                            if (_1007 ? (!(_929 < asfloat(_773))) : true)
                                            {
                                                _1029 = _787;
                                                _1030 = _773;
                                            }
                                            else
                                            {
                                                _1029 = 1023u & _933;
                                                _1030 = _931;
                                            }
                                            _1035 = asuint(((_1020 & 2147483647u) == 0u) ? asfloat(_1020) : min(asfloat(_775), asfloat(_1014)));
                                            _1036 = _1029;
                                            _1037 = _785;
                                            _1038 = _783;
                                            _1039 = (_1004 ? (!_1007) : (_1007 ? false : _1008)) ? 4294967295u : 0u;
                                            _1040 = _1030;
                                        }
                                        else
                                        {
                                            _1035 = _966;
                                            _1036 = _940;
                                            _1037 = _973;
                                            _1038 = 0u;
                                            _1039 = 0u;
                                            _1040 = _789;
                                        }
                                        uint _2748;
                                        uint _2749;
                                        uint _2750;
                                        uint _2751;
                                        uint _2752;
                                        uint _2753;
                                        if (_975)
                                        {
                                            _2748 = _1035;
                                            _2749 = _1036;
                                            _2750 = _1037;
                                            _2751 = _1038;
                                            _2752 = _1039;
                                            _2753 = _1040;
                                        }
                                        else
                                        {
                                            uint _1053;
                                            uint _1054;
                                            if ((_929 < asfloat(_783)) ? (!(0u == (131072u & _1035))) : true)
                                            {
                                                _1053 = _785;
                                                _1054 = _783;
                                            }
                                            else
                                            {
                                                _1053 = (_1036 | (_937 << 15u)) | 16384u;
                                                _1054 = _931;
                                            }
                                            _2748 = _775;
                                            _2749 = _787;
                                            _2750 = _1053;
                                            _2751 = _1054;
                                            _2752 = 0u;
                                            _2753 = _773;
                                        }
                                        _1061 = _2748;
                                        _1062 = _2749;
                                        _1063 = _2750;
                                        _1064 = _2751;
                                        _1065 = _2752;
                                        _1066 = _2753;
                                    }
                                    else
                                    {
                                        _1061 = _966;
                                        _1062 = _940;
                                        _1063 = _970;
                                        _1064 = 0u;
                                        _1065 = 0u;
                                        _1066 = _789;
                                    }
                                    uint _2739;
                                    uint _2740;
                                    uint _2741;
                                    uint _2742;
                                    uint _2743;
                                    uint _2744;
                                    uint _2745;
                                    uint _2746;
                                    uint _2747;
                                    if (_972)
                                    {
                                        _2739 = _1066;
                                        _2740 = _1061;
                                        _2741 = _777;
                                        _2742 = _779;
                                        _2743 = _1064;
                                        _2744 = _1063;
                                        _2745 = _1062;
                                        _2746 = _1065;
                                        _2747 = _1066;
                                    }
                                    else
                                    {
                                        uint _1071;
                                        uint _1072;
                                        if (_929 < asfloat(_777))
                                        {
                                            _1071 = _931;
                                            _1072 = 1u + (1023u & _933);
                                        }
                                        else
                                        {
                                            _1071 = _777;
                                            _1072 = _779;
                                        }
                                        _2739 = _773;
                                        _2740 = _775;
                                        _2741 = _1071;
                                        _2742 = _1072;
                                        _2743 = _783;
                                        _2744 = _785;
                                        _2745 = _787;
                                        _2746 = 0u;
                                        _2747 = _773;
                                    }
                                    _774 = _2739;
                                    _776 = _2740;
                                    _778 = _2741;
                                    _780 = _2742;
                                    _784 = _2743;
                                    _786 = _2744;
                                    _788 = _2745;
                                    _1081 = _2746;
                                    _790 = _2747;
                                }
                                else
                                {
                                    _774 = _773;
                                    _776 = _775;
                                    _778 = _777;
                                    _780 = _779;
                                    _784 = _783;
                                    _786 = _785;
                                    _788 = _787;
                                    _1081 = 0u;
                                    _790 = _789;
                                }
                                bool _1082 = !_969;
                                uint _1085 = _781 | _931;
                                _782 = _1082 ? asuint(((_1085 & 2147483647u) == 0u) ? asfloat(_1085) : min(asfloat(_781), _929)) : _781;
                                if ((_1082 ? 0u : _1081) == 4294967295u)
                                {
                                    _736.CommitNonOpaqueTriangleHit();
                                }
                                _773 = _774;
                                _775 = _776;
                                _777 = _778;
                                _779 = _780;
                                _781 = _782;
                                _783 = _784;
                                _785 = _786;
                                _787 = _788;
                                _789 = _790;
                            }
                            uint _2679;
                            uint _2683;
                            uint _2687;
                            uint _2691;
                            uint _2695;
                            uint _2699;
                            uint _2703;
                            uint _2707;
                            uint _2711;
                            uint _2715;
                            uint _2719;
                            uint _2723;
                            uint _2727;
                            uint _2731;
                            uint _2735;
                            bool _2770;
                            {
                                bool _810;
                                float _811;
                                bool _812;
                                float _813;
                                float _814;
                                uint _815;
                                uint _816;
                                uint _817;
                                uint _818;
                                if (_767)
                                {
                                    uint _796 = _736.CommittedStatus();
                                    float _798 = _736.CommittedRayT();
                                    bool _799 = false;
                                    float2 _801 = 0.0f.xx;
                                    float2 _803 = 0.0f.xx;
                                    uint _805 = 0u;
                                    uint _806 = 0u;
                                    uint _807 = 0u;
                                    uint _809 = 0u;
                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                    [branch] if (_796 == 1u)
                                    {
                                        _799 = _736.CommittedTriangleFrontFace();
                                        _801 = _736.CommittedTriangleBarycentrics();
                                        _803 = _736.CommittedTriangleBarycentrics();
                                        _805 = _736.CommittedInstanceContributionToHitGroupIndex();
                                        _806 = _736.CommittedInstanceIndex();
                                        _807 = _736.CommittedGeometryIndex();
                                        _809 = _736.CommittedPrimitiveIndex();
                                    }
                                    _810 = _796 == 1u;
                                    _811 = _798;
                                    _812 = _799;
                                    _813 = _801.x;
                                    _814 = _803.y;
                                    _815 = _805;
                                    _816 = _806;
                                    _817 = _807 << 8u;
                                    _818 = _809;
                                }
                                else
                                {
                                    _810 = false;
                                    _811 = 0.0f;
                                    _812 = false;
                                    _813 = 0.0f;
                                    _814 = 0.0f;
                                    _815 = 0u;
                                    _816 = 0u;
                                    _817 = 0u;
                                    _818 = 0u;
                                }
                                uint _824 = _810 ? _817 : 0u;
                                uint _828 = uint(_810);
                                uint _829 = _810 ? asuint(_811) : _524;
                                uint _830 = _810 ? (_812 ? 254u : 255u) : 0u;
                                float _835 = asfloat(_829);
                                bool _842 = 0u != _828;
                                // The walk's cap flag counts as a hit (0x1044, 0x1050), and the ray then takes the
                                // nearest back face for its result (0x1074, 0x10b0).
                                bool _846 = (4294967295u == site1_cap) || (0u != (_842 ? ((4u > (4u & _828)) ? 1u : 2u) : 0u));
                                bool _849 = _846 ? false : true;
                                uint _903;
                                uint _904;
                                uint _905;
                                uint _906;
                                uint _907;
                                uint _908;
                                uint _909;
                                uint _910;
                                if (_849)
                                {
                                    _903 = _829;
                                    _904 = _828;
                                    _905 = _775;
                                    _906 = _777;
                                    _907 = _779;
                                    _908 = _830;
                                    _909 = _828;
                                    _910 = _781;
                                }
                                else
                                {
                                    float _851 = asfloat(_775);
                                    float _852 = 9.9999997473787516355514526367188e-05f + _851;
                                    bool _854 = (4294967295u == site1_cap) || (_835 > _852);
                                    bool _859 = _846 ? (_842 ? (!_842) : true) : true;
                                    uint _861;
                                    if (_859)
                                    {
                                        _861 = 0u;
                                    }
                                    else
                                    {
                                        _861 = _824 >> 8u;
                                    }
                                    uint _862 = _861 + (16777215u & (_810 ? _815 : 0u));
                                    bool _863 = _846 ? _854 : false;
                                    uint _868;
                                    if (_846 ? (_842 ? _854 : true) : true)
                                    {
                                        _868 = _863 ? 1023u : 0u;
                                    }
                                    else
                                    {
                                        _868 = _824 >> 8u;
                                    }
                                    uint _870 = _829 | _775;
                                    uint _876 = _863 ? asuint(((_870 & 2147483647u) == 0u) ? asfloat(_870) : min(_835, _851)) : _829;
                                    uint _879 = _863 ? 0u : _777;
                                    uint _880 = _863 ? 4294836224u : _830;
                                    uint _2754;
                                    uint _2755;
                                    uint _2756;
                                    uint _2757;
                                    uint _2759;
                                    uint _2760;
                                    uint _2761;
                                    if (_846 ? _854 : true)
                                    {
                                        _2754 = _876;
                                        _2755 = _868;
                                        _2756 = _863 ? 4294967295u : _775;
                                        _2757 = _879;
                                        _2759 = _880;
                                        _2760 = _863 ? 0u : _828;
                                        _2761 = _862;
                                    }
                                    else
                                    {
                                        uint _883;
                                        if (_859)
                                        {
                                            _883 = 4294967295u;
                                        }
                                        else
                                        {
                                            _883 = _810 ? _818 : 0u;
                                        }
                                        _2754 = _876;
                                        _2755 = _868;
                                        _2756 = _883;
                                        _2757 = (_846 ? (_854 ? false : (asfloat(_879) <= asfloat(_876))) : false) ? (130048u & (_779 << 10u)) : 0u;
                                        _2759 = (_810 ? _816 : 0u) << 17u;
                                        _2760 = uint(_846 ? (_854 ? false : (254u == _880)) : false);
                                        _2761 = _862;
                                    }
                                    _903 = _2754;
                                    _904 = _2755;
                                    _905 = _2756;
                                    _906 = _2757;
                                    _907 = 1u;
                                    _908 = _2759;
                                    _909 = _2760;
                                    _910 = _2761;
                                }
                                bool _918 = _846 ? false : (10000.0f > asfloat(_905));
                                _2679 = _849 ? 0u : (_810 ? asuint(_814) : 0u);
                                _2683 = _849 ? 0u : (_810 ? asuint(_813) : 0u);
                                _2687 = _849 ? (_918 ? _905 : 3212836864u) : _903;
                                _2691 = (asfloat(_773) <= _835) ? _787 : 31u;
                                _2695 = uint(asfloat(_781) <= _835);
                                _2699 = _849 ? (_918 ? 1023u : 4294967295u) : _904;
                                _2703 = _849 ? 4294967295u : _905;
                                _2707 = _849 ? 0u : _906;
                                _2711 = _849 ? uint(_918) : _907;
                                _2715 = _849 ? 4294836224u : _908;
                                _2719 = _849 ? 0u : _909;
                                _2723 = _849 ? 4294967295u : _910;
                                _2727 = (asfloat(_783) < _835) ? _785 : 0u;
                                _2731 = _658;
                                _2735 = _445;
                                _2770 = true;
                            }
                            _2680 = _2679;
                            _2684 = _2683;
                            _2688 = _2687;
                            _2692 = _2691;
                            _2696 = _2695;
                            _2700 = _2699;
                            _2704 = _2703;
                            _2708 = _2707;
                            _2712 = _2711;
                            _2716 = _2715;
                            _2720 = _2719;
                            _2724 = _2723;
                            _2728 = _2727;
                            _2732 = _2731;
                            _2736 = _2735;
                            _2763 = false;
                            _2771 = _2770;
                        }
                        _2681 = _2680;
                        _2685 = _2684;
                        _2689 = _2688;
                        _2693 = _2692;
                        _2697 = _2696;
                        _2701 = _2700;
                        _2705 = _2704;
                        _2709 = _2708;
                        _2713 = _2712;
                        _2717 = _2716;
                        _2721 = _2720;
                        _2725 = _2724;
                        _2729 = _2728;
                        _2733 = _2732;
                        _2737 = _2736;
                        _2764 = _2763;
                        _2772 = _2771;
                    }
                    _2682 = _2681;
                    _2686 = _2685;
                    _2690 = _2689;
                    _2694 = _2693;
                    _2698 = _2697;
                    _2702 = _2701;
                    _2706 = _2705;
                    _2710 = _2709;
                    _2714 = _2713;
                    _2718 = _2717;
                    _2722 = _2721;
                    _2726 = _2725;
                    _2730 = _2729;
                    _2734 = _2733;
                    _2738 = _2737;
                    _2765 = _2764;
                    _2773 = _2772;
                }
                _1094 = _2682;
                _1095 = _2686;
                _1096 = _2690;
                _1097 = _2694;
                _1098 = _2698;
                _1099 = _2702;
                _1100 = _2706;
                _1101 = _2710;
                _1102 = _2714;
                _1103 = _2718;
                _1104 = _2722;
                _1105 = _2726;
                _1106 = _2730;
                _1107 = _2734;
                _1108 = _2738;
                _2766 = _2765;
                _2655 = _2773;
            }
            bool _2653;
            if (_2655)
            {
                bool _1109 = 0u == _1102;
                bool _1110 = 1023u == _1099;
                uint _2166;
                uint _2167;
                uint _2168;
                if (_1109 ? false : (!_1110))
                {
                    _2166 = _1104;
                    _2167 = _1105;
                    _2168 = _1106;
                }
                else
                {
                    uint _2022;
                    uint _2023;
                    uint _2024;
                    uint _2025;
                    uint _2026;
                    uint _2028;
                    if (_1109)
                    {
                        uint _2670;
                        uint _2672;
                        uint _2674;
                        uint _2678;
                        if (1u == (1u & (_1106 >> 14u)))
                        {
                            uint _1119 = (16383u & _1106) * 116u;
                            uint _1124 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                            uint _1132 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1124, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _1133 = _1119 + _1132;
                            uint _1136 = min(_1124, 999999u);
                            uint _2669;
                            uint _2671;
                            uint _2673;
                            uint _2677;
                            if (1u == (1u & (asuint(asfloat(heap_ByteAddressBuffer(_1136).Load<uint>((min(((_1133 < _1132) ? _1119 : _1133), 2147483584u) >> 2u) * 4 + 0))) >> 16u)))
                            {
                                uint _1147 = _1119 + 12u;
                                uint _1153 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                uint _1161 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1153, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1162 = _1147 + _1161;
                                uint _1165 = min(_1153, 999999u);
                                uint _1173 = _1119 + 16u;
                                uint _1174 = _1173 + _1161;
                                uint _1190 = min(((asuint(asfloat(heap_ByteAddressBuffer(_1165).Load<uint>((min(((_1162 < _1161) ? _1147 : _1162), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _1192 = min(_1190, 999999u);
                                uint _1196 = min((min(_1190, 2097151u) << 2u), 2147483584u);
                                uint _1203 = min(asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0))), 2147483584u) >> 2u;
                                float2 _1211 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>(_1203 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((_1203 + 1u) * 4 + 0)));
                                uint _1223 = ((asuint(_1211.x) << 4u) & 2097136u) | 12u;
                                uint _1224 = _1223 + (262140u & (_1106 >> 13u));
                                uint _1229 = asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0)));
                                uint _1230 = _1224 + _1229;
                                uint _1238 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((min(((_1230 < _1229) ? _1224 : _1230), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1246 = asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0)));
                                uint _1247 = 12u + (32752u & (_1238 >> 17u));
                                uint _1248 = _1247 + _1246;
                                uint _1252 = min(((_1248 < _1246) ? _1247 : _1248), 2147483584u) >> 2u;
                                float2 _1259 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>(_1252 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((_1252 + 1u) * 4 + 0)));
                                uint _1275 = (_1223 + (asuint(_1211.y) << 2u)) + ((((asuint(_1259.x) << 2u) & 65536u) | (65535u & asuint(_1259.y))) << 1u);
                                uint _1276 = _1275 + (254u & (_1238 << 1u));
                                uint _1277 = 2147483644u & _1276;
                                uint _1283 = asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0)));
                                uint _1284 = _1277 + _1283;
                                uint _1292 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((min(((_1284 < _1283) ? _1277 : _1284), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1299 = _1275 + (254u & (_1238 >> 6u));
                                uint _1302 = 2147483644u & _1299;
                                uint _1307 = asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0)));
                                uint _1308 = _1302 + _1307;
                                uint _1316 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((min(((_1308 < _1307) ? _1302 : _1308), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1323 = _1275 + (254u & (_1238 >> 13u));
                                uint _1325 = 2147483644u & _1323;
                                uint _1331 = asuint(asfloat(view_shifts.Load<uint>((_1196 >> 2u) * 4 + 0)));
                                uint _1332 = _1325 + _1331;
                                uint _1340 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1192)).Load<uint>((min(((_1332 < _1331) ? _1325 : _1332), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1341 = _1119 + 108u;
                                uint _1347 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                uint _1355 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1347, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1356 = _1341 + _1355;
                                uint _1359 = min(_1347, 999999u);
                                uint _1374 = asuint(asfloat(heap_ByteAddressBuffer(_1359).Load<uint>((min(((_1356 < _1355) ? _1341 : _1356), 2147483584u) >> 2u) * 4 + 0))) * 48u;
                                uint _1379 = asuint(asfloat(table_lists.Load<uint>((min((((_124 + 1152u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1387 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1379, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1388 = _1374 + _1387;
                                uint _1391 = min(_1379, 999999u);
                                uint _1401 = min(((asuint(asfloat(heap_ByteAddressBuffer(_1165).Load<uint>((min(((_1174 < _1161) ? _1173 : _1174), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u);
                                uint _1402 = min(_1401, 999999u);
                                uint _1406 = min((min(_1401, 2097151u) << 2u), 2147483584u);
                                uint _1411 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                uint _1412 = 12u + _1411;
                                uint _1420 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1412 < _1411) ? 12u : _1412), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1422 = _1420 >> 7u;
                                uint _1423 = 15u & _1420;
                                uint _1426 = 33554428u & _1422;
                                bool _1428 = 2u == _1423;
                                uint _1430 = ((60u & (_1420 >> 3u)) << 8u) >> 8u;
                                uint _1432 = (((1u == (1u & (_1276 >> 1u))) ? (_1292 >> 16u) : (65535u & _1292)) << 8u) >> 8u;
                                uint _1434 = (_1430 * _1432) + _1426;
                                uint _1456;
                                uint _1457;
                                if (_1428)
                                {
                                    uint _1439 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1440 = _1434 + _1439;
                                    uint _1444 = min(((_1440 < _1439) ? _1434 : _1440), 2147483584u) >> 2u;
                                    float2 _1451 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>(_1444 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((_1444 + 1u) * 4 + 0)));
                                    _1456 = asuint(_1451.x);
                                    _1457 = asuint(_1451.y);
                                }
                                else
                                {
                                    _1456 = _1422;
                                    _1457 = _1423;
                                }
                                uint _1512;
                                uint _1513;
                                uint _1514;
                                if (_1428)
                                {
                                    _1512 = _1456;
                                    _1513 = _1457;
                                    _1514 = _1107;
                                }
                                else
                                {
                                    uint _1462 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1463 = 124u + _1462;
                                    float _1471 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1463 < _1462) ? 124u : _1463), 2147483584u) >> 2u) * 4 + 0));
                                    uint _1476 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1477 = _1434 + _1476;
                                    uint _1485 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1477 < _1476) ? _1434 : _1477), 2147483584u) >> 2u) * 4 + 0)));
                                    float _1490 = float(int(uint(int((_1485 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1492 = max(_1490, -1.0f);
                                    float _1499 = float(int(uint(int(((_1485 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1500 = max(_1499, -1.0f);
                                    float _1501 = _1492 * _1471;
                                    bool _1503 = _1471 == 0.0f;
                                    float _1507 = _1500 * _1471;
                                    _1512 = asuint(((_1492 == 0.0f) || _1503) ? 0.0f : _1501);
                                    _1513 = asuint(((_1500 == 0.0f) || _1503) ? 0.0f : _1507);
                                    _1514 = asuint(_1492);
                                }
                                uint _1516 = (((1u == (1u & (_1299 >> 1u))) ? (_1316 >> 16u) : (65535u & _1316)) << 8u) >> 8u;
                                uint _1518 = (_1430 * _1516) + _1426;
                                uint _1540;
                                uint _1541;
                                if (_1428)
                                {
                                    uint _1523 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1524 = _1518 + _1523;
                                    uint _1528 = min(((_1524 < _1523) ? _1518 : _1524), 2147483584u) >> 2u;
                                    float2 _1535 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>(_1528 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((_1528 + 1u) * 4 + 0)));
                                    _1540 = asuint(_1535.x);
                                    _1541 = asuint(_1535.y);
                                }
                                else
                                {
                                    _1540 = _1108;
                                    _1541 = 0u;
                                }
                                uint _1594;
                                uint _1595;
                                uint _1596;
                                if (_1428)
                                {
                                    _1594 = _1514;
                                    _1595 = _1540;
                                    _1596 = _1541;
                                }
                                else
                                {
                                    uint _1546 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1547 = 124u + _1546;
                                    float _1554 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1547 < _1546) ? 124u : _1547), 2147483584u) >> 2u) * 4 + 0));
                                    uint _1560 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1561 = _1518 + _1560;
                                    uint _1569 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1561 < _1560) ? _1518 : _1561), 2147483584u) >> 2u) * 4 + 0)));
                                    float _1574 = float(int(uint(int((_1569 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1575 = max(_1574, -1.0f);
                                    float _1581 = float(int(uint(int(((_1569 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1582 = max(_1581, -1.0f);
                                    float _1583 = _1575 * _1554;
                                    bool _1585 = _1554 == 0.0f;
                                    float _1589 = _1582 * _1554;
                                    _1594 = asuint(_1554);
                                    _1595 = asuint(((_1575 == 0.0f) || _1585) ? 0.0f : _1583);
                                    _1596 = asuint(((_1582 == 0.0f) || _1585) ? 0.0f : _1589);
                                }
                                float _1599 = asfloat(_1595) + asfloat(_1512);
                                float _1602 = asfloat(_1596) + asfloat(_1513);
                                uint _1604 = (((1u == (1u & (_1323 >> 1u))) ? (_1340 >> 16u) : (65535u & _1340)) << 8u) >> 8u;
                                uint _1606 = (_1430 * _1604) + _1426;
                                uint _1628;
                                uint _1629;
                                if (_1428)
                                {
                                    uint _1611 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1612 = _1606 + _1611;
                                    uint _1616 = min(((_1612 < _1611) ? _1606 : _1612), 2147483584u) >> 2u;
                                    float2 _1623 = asfloat(uint2(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>(_1616 * 4 + 0), heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((_1616 + 1u) * 4 + 0)));
                                    _1628 = asuint(_1623.x);
                                    _1629 = asuint(_1623.y);
                                }
                                else
                                {
                                    _1628 = _1518;
                                    _1629 = _1594;
                                }
                                uint _1681;
                                uint _1682;
                                if (_1428)
                                {
                                    _1681 = _1628;
                                    _1682 = _1629;
                                }
                                else
                                {
                                    uint _1634 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1635 = 124u + _1634;
                                    float _1642 = asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1635 < _1634) ? 124u : _1635), 2147483584u) >> 2u) * 4 + 0));
                                    uint _1647 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                    uint _1648 = _1606 + _1647;
                                    uint _1656 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1648 < _1647) ? _1606 : _1648), 2147483584u) >> 2u) * 4 + 0)));
                                    float _1661 = float(int(uint(int((_1656 & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1662 = max(_1661, -1.0f);
                                    float _1668 = float(int(uint(int(((_1656 >> 16u) & 65535u) << 16u) >> int(16u)))) / 32767.0f;
                                    float _1669 = max(_1668, -1.0f);
                                    float _1670 = _1662 * _1642;
                                    bool _1672 = _1642 == 0.0f;
                                    float _1676 = _1669 * _1642;
                                    _1681 = asuint(((_1662 == 0.0f) || _1672) ? 0.0f : _1670);
                                    _1682 = asuint(((_1669 == 0.0f) || _1672) ? 0.0f : _1676);
                                }
                                uint _1683 = _1119 + 52u;
                                uint _1689 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                uint _1697 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1689, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1698 = _1683 + _1697;
                                uint _1701 = min(_1689, 999999u);
                                float _1715 = _1599 + asfloat(_1681);
                                float _1717 = _1602 + asfloat(_1682);
                                float _1718 = 0.3333333432674407958984375f * _1715;
                                float _1722 = 0.3333333432674407958984375f * _1717;
                                float4 _1735 = heap_Texture2D_float4(NonUniformResourceIndex(min(min(((asuint(asfloat(heap_ByteAddressBuffer(_1701).Load<uint>((min(((_1698 < _1697) ? _1683 : _1698), 2147483584u) >> 2u) * 4 + 0))) << 5u) >> 5u), 606782u), 999999u))).SampleLevel(_61, float2((_1715 == 0.0f) ? 0.0f : _1718, (_1717 == 0.0f) ? 0.0f : _1722), 0.0f);
                                float _1737 = _1735.x;
                                float _1738 = _1735.y;
                                float _1739 = _1735.z;
                                uint _1740 = (65535u & asuint(asfloat(heap_ByteAddressBuffer(_1391).Load<uint>((min(((_1388 < _1387) ? _1374 : _1388), 2147483584u) >> 2u) * 4 + 0)))) * 8u;
                                uint _1745 = asuint(asfloat(table_lists.Load<uint>((min((((_124 + 928u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1753 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1745, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1754 = _1740 + _1753;
                                uint _1757 = min(_1745, 999999u);
                                float _1763 = asfloat(heap_ByteAddressBuffer(_1757).Load<uint>((min(((_1754 < _1753) ? _1740 : _1754), 2147483584u) >> 2u) * 4 + 0));
                                uint _1796;
                                if (0.0f > _1763)
                                {
                                    uint _1766 = _1119 + 112u;
                                    uint _1772 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                    uint _1780 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1772, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _1781 = _1766 + _1780;
                                    uint _1784 = min(_1772, 999999u);
                                    _1796 = asuint(spvUnpackHalf2x16(asuint(asfloat(heap_ByteAddressBuffer(_1784).Load<uint>((min(((_1781 < _1780) ? _1766 : _1781), 2147483584u) >> 2u) * 4 + 0))) & 65535u).x);
                                }
                                else
                                {
                                    _1796 = asuint(_1763);
                                }
                                uint _1801 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                uint _1802 = 4u + _1801;
                                uint _1810 = asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1802 < _1801) ? 4u : _1802), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1814 = 33554428u & (_1810 >> 7u);
                                uint _1816 = ((60u & (_1810 >> 3u)) << 8u) >> 8u;
                                uint _1818 = (_1816 * _1432) + _1814;
                                uint _1823 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                uint _1824 = _1818 + _1823;
                                uint _1837 = (_1816 * _1516) + _1814;
                                uint _1842 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                uint _1843 = _1837 + _1842;
                                uint _1856 = (_1816 * _1604) + _1814;
                                uint _1861 = asuint(asfloat(view_shifts.Load<uint>((_1406 >> 2u) * 4 + 0)));
                                uint _1862 = _1856 + _1861;
                                uint _1871 = _1119 + 60u;
                                uint _1876 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                                uint _1884 = asuint(asfloat(view_shifts.Load<uint>((min((min(_1876, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _1885 = _1871 + _1884;
                                uint _1888 = min(_1876, 999999u);
                                uint _1899 = asuint(asfloat(heap_ByteAddressBuffer(_1888).Load<uint>((min(((_1885 < _1884) ? _1871 : _1885), 2147483584u) >> 2u) * 4 + 0))) << 5u;
                                uint _1903;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _1904 = _1899;
                                    uint _1912_dummy_parameter;
                                    uint _1913 = spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_1904 >> 5u), 606782u), 999999u))), 0u, _1912_dummy_parameter) - 1u;
                                    _1903 = ((_1913 << 30u) >> 30u) | (((_1913 >> 2u) & 16383u) << 2u);
                                }
                                uint _1941;
                                // The lane's own texture (on the console a waterfall loop over the wave's textures).
                                {
                                    uint _1928 = _1899;
                                    uint _1935;
                                    spvTextureSize(heap_Texture1D_float4(NonUniformResourceIndex(min(min((_1928 >> 5u), 606782u), 999999u))), 0u, _1935);
                                    _1941 = ((2147487660u | ((_1935 - 1u) << 16u)) >> 12u) & 15u;
                                }
                                uint _1945 = (1u + ((_1903 << 16u) >> 16u)) >> (_1941 & 31u);
                                uint _1946 = _1945 & 7u;
                                uint _1948 = uint(asfloat(_1796));
                                uint _1954 = _1945 >> ((8u - _1946) & 31u);
                                float _1958 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1824 < _1823) ? _1818 : _1824), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                uint _1959 = ((_1948 >= _1954) ? (4294967295u + _1954) : _1948) * (256u >> (_1946 & 31u));
                                uint _1964 = min(min((_1899 >> 5u), 606782u), 999999u);
                                float4 _1967 = heap_Texture1D_float4(NonUniformResourceIndex(_1964)).Load(int2(_1959 + uint(_1958), 0u));
                                float _1971 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1843 < _1842) ? _1837 : _1843), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float4 _1974 = heap_Texture1D_float4(NonUniformResourceIndex(_1964)).Load(int2(_1959 + uint(_1971), 0u));
                                float _1978 = 0.5f + float((asuint(asfloat(heap_ByteAddressBuffer(NonUniformResourceIndex(_1402)).Load<uint>((min(((_1862 < _1861) ? _1856 : _1862), 2147483584u) >> 2u) * 4 + 0))) >> 16u) & 255u);
                                float _1979 = _1974.x + _1967.x;
                                float _1980 = _1974.y + _1967.y;
                                float _1981 = _1974.z + _1967.z;
                                float4 _1984 = heap_Texture1D_float4(NonUniformResourceIndex(_1964)).Load(int2(_1959 + uint(_1978), 0u));
                                float _1988 = _1979 + _1984.x;
                                float _1989 = 0.3333333432674407958984375f * _1737;
                                float _1991 = (_1737 == 0.0f) ? 0.0f : _1989;
                                float _1992 = _1980 + _1984.y;
                                float _1993 = _1981 + _1984.z;
                                float _1994 = 0.3333333432674407958984375f * _1738;
                                float _1996 = (_1738 == 0.0f) ? 0.0f : _1994;
                                float _1997 = 0.3333333432674407958984375f * _1739;
                                float _1999 = (_1739 == 0.0f) ? 0.0f : _1997;
                                float _2000 = _1991 * _1988;
                                float _2006 = _1996 * _1992;
                                float _2012 = _1999 * _1993;
                                _2669 = asuint(((_1999 == 0.0f) || (_1993 == 0.0f)) ? 0.0f : _2012);
                                _2671 = asuint(((_1996 == 0.0f) || (_1992 == 0.0f)) ? 0.0f : _2006);
                                _2673 = asuint(((_1991 == 0.0f) || (_1988 == 0.0f)) ? 0.0f : _2000);
                                _2677 = _1104;
                            }
                            else
                            {
                                _2669 = 1065353216u;
                                _2671 = 1065353216u;
                                _2673 = 1065353216u;
                                _2677 = _1104;
                            }
                            _2670 = _2669;
                            _2672 = _2671;
                            _2674 = _2673;
                            _2678 = _2677;
                        }
                        else
                        {
                            _2670 = 1065353216u;
                            _2672 = 1065353216u;
                            _2674 = 1065353216u;
                            _2678 = _1104;
                        }
                        _2022 = 1176256512u;
                        _2023 = _2670;
                        _2024 = _2672;
                        _2025 = _2674;
                        _2026 = 32768u;
                        _2028 = _2678;
                    }
                    else
                    {
                        _2022 = 0u;
                        _2023 = 0u;
                        _2024 = 0u;
                        _2025 = 0u;
                        _2026 = 0u;
                        _2028 = 0u;
                    }
                    uint _2033 = asuint(asfloat(table_lists.Load<uint>((_143 >> 2u) * 4 + 0)));
                    uint _2034 = min(_2033, 999999u);
                    uint _2043 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2033, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _2044 = 1008u + _2043;
                    uint _2053 = 1012u + _2043;
                    uint _2061 = asuint(asfloat(heap_ByteAddressBuffer(_2034).Load<uint>((min(((_2053 < _2043) ? 1012u : _2053), 2147483584u) >> 2u) * 4 + 0)));
                    float _2071 = (((1023680776u | _2023) & 2147483647u) == 0u) ? asfloat(1023680776u & _2023) : max(0.0322580635547637939453125f, asfloat(_2023));
                    float _2079 = (((1023680776u | _2024) & 2147483647u) == 0u) ? asfloat(1023680776u & _2024) : max(0.0322580635547637939453125f, asfloat(_2024));
                    float _2087 = (((1023680776u | _2025) & 2147483647u) == 0u) ? asfloat(1023680776u & _2025) : max(0.0322580635547637939453125f, asfloat(_2025));
                    float _2088 = 31.0f * _2071;
                    float _2092 = 31.0f * _2079;
                    float _2095 = 31.0f * _2087;
                    uint _2103 = (uint((_2079 == 0.0f) ? 0.0f : _2092) << 5u) | uint((_2087 == 0.0f) ? 0.0f : _2095);
                    uint _2118 = min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 256u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                    uint _2139 = ((_2061 * _199) + _202) + ((_2061 * _195) * asuint(asfloat(heap_ByteAddressBuffer(_2034).Load<uint>((min(((_2044 < _2043) ? 1008u : _2044), 2147483584u) >> 2u) * 4 + 0))));
                    uint _2140 = 255u & _2103;
                    uint _2143 = (_2139 << 2u) + (_2139 << 1u);
                    heap_RWBuffer_float4(_2118)[min(_2143, 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_2118)[min((1u | _2143), 134217727u)] = 0.0f.xxxx;
                    heap_RWBuffer_float4(_2118)[min((2u + _2143), 134217727u)] = asfloat(_2140).xxxx;
                    heap_RWBuffer_float4(_2118)[min((3u + _2143), 134217727u)] = asfloat(((((uint((_2071 == 0.0f) ? 0.0f : _2088) << 10u) | _2026) | _2103) >> 8u) & 255u).xxxx;
                    heap_RWBuffer_float4(_2118)[min((4u + _2143), 134217727u)] = 0.0f.xxxx;
                    float _2161 = asfloat(_2022);
                    heap_RWTexture3D_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[uint3(_195, _199, _202)] = float4(_2161, 0.0f, 0.0f, _2161);
                    heap_RWBuffer_float4(_2118)[min((5u + _2143), 134217727u)] = 0.0f.xxxx;
                    _2166 = _2028;
                    _2167 = _2022;
                    _2168 = _2140;
                }
                if (!(_1109 || _1110))
                {
                    uint _2170 = 16383u & _2167;
                    uint _2171 = _2170 * 116u;
                    uint _2176 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                    uint _2184 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2176, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _2185 = _2171 + _2184;
                    uint _2188 = min(_2176, 999999u);
                    if (4290772992u > asuint(asfloat(heap_ByteAddressBuffer(_2188).Load<uint>((min(((_2185 < _2184) ? _2171 : _2185), 2147483584u) >> 2u) * 4 + 0))))
                    {
                        uint _2207 = asuint(asfloat(table_lists.Load<uint>((min((((_95 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2218 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2207, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2219 = _2170 * 4u;
                        uint _2220 = _2219 + _2218;
                        uint _2226;
                        heap_RWByteAddressBuffer(min(_2207, 999999u)).InterlockedAdd((min(((_2220 < _2218) ? _2219 : _2220), 2147483584u) >> 2u) * 4 + 0, 1u, _2226);
                    }
                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(_523, 134217727u)] = asfloat(_2168).xxxx;
                }
                uint _2371;
                bool _2659;
                bool _2769;
                if (_527)
                {
                    _2371 = 31u;
                    _2769 = _2766;
                    _2659 = true;
                }
                else
                {
                    uint _2663;
                    bool _2768;
                    bool _2775;
                    if ((((516u >> _473) & 1u) != 0u) || ((((516u >> _495) & 1u) != 0u) || (((516u >> _518) & 1u) != 0u)))
                    {
                        _2663 = 31u;
                        _2768 = _2766;
                        _2775 = true;
                    }
                    else
                    {
                        _65[(countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)) << 2u) >> 2u] = 4294967295u;
                        float _2264 = asfloat(_524);
                        bool _2281 = (((0.0f <= _2264) && (!(isnan(_438) || isnan(_438)))) && (!(isnan(_433) || isnan(_433)))) && (!(isnan(_444) || isnan(_444)));
                        if (_2281)
                        {
                            RayDesc _5ident = {float3(_438, _433, _444), 0.0f, float3(0.0f, 0.0f, 1.0f), _2264};
                            // Site 2 (console entry 0x2058): structure view 0, flags RAY_FLAG_CULL_BACK_FACING_TRIANGLES, mask 0x58; its candidate body runs in the Proceed() loop.
                            _2265.TraceRayInline(_48, 16u, 88u, _5ident);
                        }
                        uint _2287;
                        uint _2289;
                        _2287 = 1176256512u;
                        _2289 = 31u;
                        uint _2288;
                        uint _2290;
                        uint site2_count = 0u;
                        for (;;)
                        {
                            bool _2292;
                            if (_2281)
                            {
                                bool _2291 = _2265.Proceed();
                                _2292 = _2291;
                            }
                            else
                            {
                                _2292 = false;
                            }
                            if (!(0u != uint(_2292)))
                            {
                                break;
                            }
                            // The title's stop (console 0x2214 counts, 0x221c compares): the count reaching 0xffffffff
                            // ends the walk; nothing after it reads the count.
                            site2_count = site2_count + 1u;
                            if (site2_count == 4294967295u)
                            {
                                _2265.Abort();
                                break;
                            }
                            float _2306 = _2265.CandidateTriangleRayT();
                            uint _2308 = _2265.CandidateInstanceID();
                            uint _2309 = _2265.CandidateInstanceContributionToHitGroupIndex();
                            uint _2310 = _2265.CandidateGeometryIndex();
                            uint _2315 = (((_2310 << 8u) >> 8u) + (16777215u & _2309)) * 116u;
                            uint _2320 = asuint(asfloat(table_lists.Load<uint>((_427 >> 2u) * 4 + 0)));
                            uint _2328 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2320, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _2329 = _2315 + _2328;
                            uint _2332 = min(_2320, 999999u);
                            uint _2339 = asuint(asfloat(heap_ByteAddressBuffer(_2332).Load<uint>((min(((_2329 < _2328) ? _2315 : _2329), 2147483584u) >> 2u) * 4 + 0)));
                            uint _2340 = 4096u & _2339;
                            uint _2368;
                            if (0u == _2340)
                            {
                                uint _2342 = 2048u & _2339;
                                bool _2343 = 0u == _2342;
                                uint _2363;
                                uint _2364;
                                uint _2365;
                                if (_2343)
                                {
                                    uint _2344 = 245760u & _2339;
                                    bool _2345 = 0u == _2344;
                                    uint _2357;
                                    uint _2358;
                                    uint _2359;
                                    if (_2345)
                                    {
                                        bool _2351 = !(1u == (1u & (_2339 >> 9u)));
                                        uint _2354;
                                        uint _2355;
                                        if ((_2306 < asfloat(_2287)) ? _2351 : true)
                                        {
                                            _2354 = _2287;
                                            _2355 = _2289;
                                        }
                                        else
                                        {
                                            _2354 = asuint(_2306);
                                            _2355 = 1023u & _2308;
                                        }
                                        _2357 = _2354;
                                        _2358 = _2351 ? 4294967295u : 0u;
                                        _2359 = _2355;
                                    }
                                    else
                                    {
                                        _2357 = _2339;
                                        _2358 = _2344;
                                        _2359 = _2340;
                                    }
                                    uint _2664;
                                    uint _2665;
                                    uint _2666;
                                    if (_2345)
                                    {
                                        _2664 = _2357;
                                        _2665 = _2359;
                                        _2666 = _2358;
                                    }
                                    else
                                    {
                                        _2664 = _2287;
                                        _2665 = _2289;
                                        _2666 = 0u;
                                    }
                                    _2363 = _2664;
                                    _2364 = _2665;
                                    _2365 = _2666;
                                }
                                else
                                {
                                    _2363 = _2287;
                                    _2364 = _2289;
                                    _2365 = _2342;
                                }
                                _2288 = _2363;
                                _2290 = _2364;
                                _2368 = (!_2343) ? 0u : _2365;
                            }
                            else
                            {
                                _2288 = _2287;
                                _2290 = _2289;
                                _2368 = 0u;
                            }
                            if (_2368 == 4294967295u)
                            {
                                _2265.CommitNonOpaqueTriangleHit();
                            }
                            _2287 = _2288;
                            _2289 = _2290;
                        }
                        uint _2662;
                        bool _2774;
                        {
                            bool _2298;
                            float _2299;
                            if (_2281)
                            {
                                uint _2295 = _2265.CommittedStatus();
                                float _2297 = _2265.CommittedRayT();
                                _2298 = _2295 == 1u;
                                _2299 = _2297;
                            }
                            else
                            {
                                _2298 = false;
                                _2299 = 0.0f;
                            }
                            _2662 = (asfloat(_2287) <= asfloat(_2298 ? asuint(_2299) : _524)) ? _2289 : 31u;
                            _2774 = true;
                        }
                        _2663 = _2662;
                        _2768 = false;
                        _2775 = _2774;
                    }
                    _2371 = _2663;
                    _2769 = _2768;
                    _2659 = _2775;
                }
                if (_2659)
                {
                    if (31u != _2371)
                    {
                        uint _2382 = asuint(asfloat(table_lists.Load<uint>((min((((_124 + 480u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2383 = min(_2382, 999999u);
                        uint _2392 = asuint(asfloat(view_shifts.Load<uint>((min((min(_2382, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _2393 = _2371 * 4u;
                        uint _2394 = _2393 + _2392;
                        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(_523, 134217727u)] = asfloat(65535u & asuint(asfloat(heap_ByteAddressBuffer(_2383).Load<uint>((min(((_2394 < _2392) ? _2393 : _2394), 2147483584u) >> 2u) * 4 + 0)))).xxxx;
                    }
                    float _2420 = asfloat(_1094);
                    float _2421 = 2047.0f * _2420;
                    float _2425 = asfloat(_1095);
                    float _2426 = 2047.0f * _2425;
                    uint _2432 = _1096 & 2147483647u;
                    uint _2433 = _2432 - 939524096u;
                    uint _2440 = ((_2433 + 4095u) + ((_2433 >> 13u) & 1u)) >> 13u;
                    uint _2447 = _2432 >> 23u;
                    uint _2448 = 126u - _2447;
                    uint _2451 = (_2448 > 31u) ? 31u : _2448;
                    uint _2456 = (_2447 == 0u) ? 0u : ((_2432 & 8388607u) | 8388608u);
                    uint _2457 = _2456 >> _2451;
                    uint _2458 = _2451 - 1u;
                    uint _2505 = (_523 << 1u) + _523;
                    uint _2519 = min(asuint(asfloat(table_lists.Load<uint>((min((((_95 + 192u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                    heap_RWBuffer_float4(_2519)[min(_2505, 134217727u)] = asfloat((((uint((_2420 == 0.0f) ? 0.0f : _2421) << 16u) | ((0u != _1098) ? 32768u : 0u)) | (_1097 << 27u)) | (32767u & ((_1094 & 4294901760u) | ((((_2432 > 2139095040u) ? (((_2432 >> 13u) & 1023u) | 32256u) : ((_2432 < 947912704u) ? (_2457 + (((_2456 >> _2458) & 1u) & (uint((_2456 & ((1u << _2458) - 1u)) != 0u) | (_2457 & 1u)))) : ((_2432 == 2139095040u) ? 31744u : ((_2440 >= 31744u) ? 31744u : _2440)))) | ((_1096 >> 16u) & 32768u)) & 65535u)))).xxxx;
                    heap_RWBuffer_float4(_2519)[min((1u + _2505), 134217727u)] = asfloat(((1023u & _1099) | _1101) | _1103).xxxx;
                    heap_RWBuffer_float4(_2519)[min((2u + _2505), 134217727u)] = asfloat(((((_1100 << 11u) & 268433408u) | uint((_2425 == 0.0f) ? 0.0f : _2426)) | ((0u != _1102) ? 2147483648u : 0u)) | ((0u != _2166) ? 1073741824u : 0u)).xxxx;
                }
                _2653 = _2769;
            }
            else
            {
                _2653 = _2766;
            }
            if (_2653)
            {
                return;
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
