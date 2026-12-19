// 306e8053bb5c7b83, compute: ScreenProbes_TraceRays_RayBinning_BVH_Shared_ShaderBinning_WithFar.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program with its walks left in, turned into HLSL
// (dxil-spirv, then SPIRV-Cross) with its bindings restored as the
// translation makes them (README "Bindings"): heap views through ResourceDescriptorHeap at the slots the
// translation reads from the table lists (t252 space1), this host's view heap clamps (null slot 999999), user
// data b0 space0, [WaveSize(32)] [numthreads(32, 1, 1)]. Every name is a number of the decompile. The program is
// the 32-bit form of f22a76fcb967ee59 (the top level walked by the whole wave, the instance pointer in a scalar).
//
// The changes, each a console walk from its entry E to its exit X made one host query (marked `// site N` at
// its TraceRayInline):
// - Structure views (306e8053bb5c7b83.compute.views): view 0, T5 +0x20, table at root parameter 1 dword 8 ->
//   scene0 at t248 space1 (sites 1, 3); view 1, T5 +0x60, dword 24 -> scene1 at t249 (site 2); view 2, T5 +0xc0,
//   dword 48 -> scene2 at t250 (sites 4, 5). In the translation each view's address words are user dwords
//   Other(257)/(258) of that root parameter and dword; after the change only address arithmetic that nothing
//   uses names them, and the compiled program does not read them.
// - The root loads (header +48 at 0x7f0, 0x1b20, 0x2b6c, 0x3cb4, 0x4a2c), which skip a walk on an empty
//   structure, are the constants that take the walk: a host query decides an empty structure itself.
// - The walks' memory reads (memory_copy_* on memory_pages t254, fault notes to memory_faults u253) and the
//   walks' LDS stacks (groupshared _50) go with the walks; the field loads after X1 and after the pair X2 / X3
//   are the committed hit's fields (below). t254, u253 and _50 are not declared and no memory_copy_* call is
//   left: the program reads no title memory by address.
// - Each query is traced only on lanes whose ray is not NaN and whose t max is >= 0; other lanes take the query's
//   miss values.
// - The stop. Each console walk counts its passes in a register of the lane (v18 / v22 / v22 / v34 / v37 at sites
//   1-5, 0 at E, one more per pass of the top-level and of the bottom-level loop: 0x8b8, 0xfd4 / 0x1bb8, 0x22d4 /
//   0x2bf8, 0x3304 / 0x3d48, 0x4454 / 0x4ac0, 0x51cc) and leaves where the count has reached the cap s52
//   (`v_cmp_le_u32 s52, count` at 0x159c / 0x29c4 / 0x38c4 / 0x482c / 0x55a4). s52 is T5 +0x1c0 byte 0x78
//   (`s_buffer_load_dword` at 0x608; _971 here), which the title sets to 0xFFFF. Each Proceed loop counts the
//   candidates it is entered for from 0 and, before a candidate's body, ends the query (Abort) and leaves where
//   _971 <= the count. The code after X gets the loop's count, which its cap test (s52 <= count at 0x16c0, after
//   the pair at 0x39fc, 0x490c, 0x5684: the translation's) reads, so a capped lane takes the console's capped
//   paths, and the query's committed hit as it stands. A pass of the console's walk is a node visit and a pass of
//   the loop a candidate, and a ray has no more candidates than node visits: the host's stop never ends a ray the
//   console's would not have ended, and may let one go on that the console's would have ended.
// - Sites 1-3: RAY_FLAG_CULL_BACK_FACING_TRIANGLES (cull multiplier 1 at 0xf30 / 0x2230 / 0x3260; the force
//   field is the instance's flags, 0xf1c / 0x221c / 0x324c, and the opaque test (triangle +48 bit 0 | force) != 1
//   at 0x127c / 0x2578 / 0x35ac stays the host's: no FORCE flag), mask 0xda (instance +48 & 0xda000000 at 0xaf4 /
//   0x1df4 / 0x2e34), t min 0 (`v_cmp_le_f32 0, t` at 0x121c / 0x251c / 0x354c). Each record-driven body stands
//   inside its Proceed loop; where the console reads the wave's top-level instance (s63 / s62 / s61) each lane
//   reads its own candidate's: instance +52 -> CandidateInstanceContributionToHitGroupIndex, +48 ->
//   CandidateInstanceID, +60 the base 0 with triangle +48 >> 8 -> CandidateGeometryIndex, triangle +52 / +56 by
//   kind -> CandidatePrimitiveIndex, t -> CandidateTriangleRayT. The record is T4 +0x260 [contribution +
//   geometry]; the body's -1 at J commits (CommitNonOpaqueTriangleHit). At each X: triangle and instance 1 on a
//   hit, 0 on a miss; t the committed t, else the entry's t max; hit kind 0xFE front / 0xFF back, barycentrics
//   I / den -> .x, J / den -> .y, else the entry's (0 at sites 1-2, site 2's at site 3); the loop's count; the
//   accumulators as the loop leaves them.
//   - Site 1 (E 0x8a8, X 0x1680): scene0, origin P + 1e-4 dir (v22-v24), direction v7-v9, t max v28 (T5 ray t or
//     10000.0). Body C 0x12a0, J 0x1464: 0x1000, 0x800, any of 0x3c000 reject; bit 9 rejects and keeps the
//     nearest t in v25 with instance +48 & 1023 in v32 (10000.0, 31 at E); none commits. The console also keeps
//     the nearest 0x3c000 t in v35, which nothing reads; the translation has no such value. _4305, a register the
//     walk leaves, is read only by the walks of sites 2 and 5; it is 0, its miss value. After X1, through v31 /
//     v30: +52 (0x172c) -> CommittedInstanceContributionToHitGroupIndex; +60 (0x1758, 0x17d4, 0x1884) the base 0;
//     triangle +48 (0x178c, 0x1808) -> CommittedGeometryIndex << 8; +112 (0x1850) -> CommittedInstanceIndex;
//     triangle +52 / +56 (0x18c4) -> CommittedPrimitiveIndex; each 0 on a miss.
//   - Site 2 (E 0x1ba8, X 0x2ac0): scene1, origin P + 1e-4 dir (v18-v20), t max v37 (the same t max). Body C
//     0x25a0, J 0x288c, first match: 0x1000 rejects, least t in v23; 0x800 rejects, nearest t in v30 with
//     instance +48 & 1023, + 1, in v32; any of 0x3c000 rejects, bit 31 of v40 from 0x20000, nearest t in v24 and,
//     with 0x20000 clear, v40 = bit 31 | record index | primitive << 15 | 0x4000; bit 9 rejects, nearest t in v26
//     with instance +48 & 1023 in v39; none commits. Entry values 10000.0 for the t's, 31 for v39, 0 for v32, v40.
//     _8201, a register the walk leaves, is read only by site 3's walk; it is 0, its miss value.
//   - Site 3 (E 0x2be8, X 0x39a0), on the lanes site 2 committed nothing: scene0, origin site 2's + v38 dir (v38
//     where the ray leaves the sphere), t max v25 = site 2's t max - v38. Body C 0x35d0, J 0x378c: 0x1000 rejects,
//     v23 continued; 0x800 rejects, v30 / v32 continued; any of 0x3c000 and bit 9 reject; none commits. The third
//     output (_21070) is the register the walk leaves holding 1 / dir z (_8297), as the translation gives it; on
//     these lanes nothing reads it.
//   - After X2 / X3 (one block for both, 0x3a68-0x3c04): the same eight loads as after X1, through the pointers
//     of the site whose result stands -> the fields of that site's committed hit (site 3's where it ran).
// - Sites 4 (E 0x3d38, X 0x4908) and 5 (E 0x4ab0, X 0x5680): scene2, RAY_FLAG_FORCE_NON_OPAQUE (cull multiplier 0
//   at 0x43b8 / 0x5130, force field the constant 8 at 0x43c0 / 0x5138), mask 0xff (instance +48 > 0xffffff at
//   0x3f84 / 0x4cfc), t min 0 (0x469c / 0x5414), t max 10000.0, origin P (v10 v12 v13), direction v7-v9. The body
//   (0x46f0-0x4720 / 0x5468-0x5498): a front face (hit kind 0xFE, from the denominator's sign and the instance's
//   winding: CandidateTriangleFrontFace) keeps the least t in v28 / v29 (the translation's minimum with its
//   signed-zero form), a back face commits. At X: v35 / v32 the back-face triangle 1 on a hit, 0 on a miss;
//   v16 / v28 the committed t, else 10000.0; v34 / v37 the loop's count; v28 / v29. Site 4's walk also left two
//   registers (_14613, _14614) that nothing reads on its lanes; they keep their values at E.
//
// Not established:
// - The accumulators of sites 1-3 and the front-face minima of sites 4-5 depend on which candidates are seen
//   before the committed t shrinks past them: the host's traversal order is not the console's, so the value
//   taken at equal t, v40's bit 31 and the front distances compared with fixed thresholds after X4 / X5 can
//   differ from the console's (f22a76fcb967ee59's note, "Order").
// - What the record's bits (0x1000, 0x800, 0x3c000, 0x20000, bit 9) and the outputs mean to the code after X.
// - Which scenes the three views are: the views file places them; what the title builds there is not read here.

static uint _595;
static bool _20371;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
cbuffer _44_46 : register(b0, space0)
{
    float4 _46_m0[4] : packoffset(c0);
};


// The host top level of structure view 0 (306e8053bb5c7b83.compute.views: table at root parameter 1, dword 8; sites 1, 3).
RaytracingAccelerationStructure scene0 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 24; site 2).
RaytracingAccelerationStructure scene1 : register(t249, space1);
// The host top level of structure view 2 (table at root parameter 1, dword 48; sites 4, 5).
RaytracingAccelerationStructure scene2 : register(t250, space1);
// The queries of sites 1 to 5.
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q1;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q2;
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q3;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q4;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q5;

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
    uint4 _63 = asuint(_46_m0[2u]);
    uint _68 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint _75 = ((_68 & 4294967264u) + WaveGetLaneIndex()) % 32u;
    uint4 _80 = asuint(_46_m0[1u]);
    uint _81 = _80.y;
    uint _106 = WaveReadLaneFirst(asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 64u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min((gl_WorkGroupID.x + _63.x), 134217727u)).x));
    uint _113 = _80.x;
    uint _114 = _63.y;
    uint _115 = _63.z;
    uint _116 = _63.w;
    uint4 _119 = asuint(_46_m0[3u]);
    uint _120 = _119.x;
    uint _122 = _119.z;
    uint _123 = _119.w;
    uint _145;
    uint _146;
    if (((_106 >> 27u) + 4294967295u) >= _75)
    {
        uint _140 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min(((_81 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(((_106 & 134217727u) + _75), 134217727u)).x);
        _145 = _140 >> 16u;
        _146 = 65535u & _140;
    }
    else
    {
        _145 = 4294967295u;
        _146 = 4294967295u;
    }
    uint _18893;
    if (4294967295u != _146)
    {
        uint _169 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
        uint _170 = min(_169, 999999u);
        uint _181 = asuint(asfloat(view_shifts.Load<uint>((min((min(_169, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
        uint _184 = (_146 << 7u) + _145;
        uint _185 = _146 * 12u;
        uint _187 = _185 + _181;
        uint _191 = min(((_187 < _181) ? _185 : _187), 2147483584u) >> 2u;
        float3 _202 = asfloat(uint3(heap_ByteAddressBuffer(_170).Load<uint>(_191 * 4 + 0), heap_ByteAddressBuffer(_170).Load<uint>((_191 + 1u) * 4 + 0), heap_ByteAddressBuffer(_170).Load<uint>((_191 + 2u) * 4 + 0)));
        uint _204 = asuint(_202.x);
        float _205 = _202.y;
        uint _206 = asuint(_205);
        uint _209 = min(_184, 134217727u);
        uint _212 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_113 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(_209).x);
        uint _18735;
        uint _18736;
        uint _18737;
        uint _18738;
        uint _18739;
        uint _18740;
        uint _18741;
        uint _18742;
        uint _18743;
        uint _18744;
        uint _18745;
        uint _18746;
        uint _18747;
        uint _18748;
        uint _18749;
        uint _18750;
        if ((!(0.0f <= _205)) || (1073741823u < _212))
        {
            _18735 = _206;
            _18736 = 31u;
            _18737 = 65535u;
            _18738 = 0u;
            _18739 = 4294967295u;
            _18740 = 4294967295u;
            _18741 = 0u;
            _18742 = 0u;
            _18743 = 4294967295u;
            _18744 = 3212836864u;
            _18745 = 0u;
            _18746 = 0u;
            _18747 = 0u;
            _18748 = 0u;
            _18749 = 0u;
            _18750 = 0u;
        }
        else
        {
            uint _227 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _228 = min(_227, 999999u);
            uint _237 = asuint(asfloat(view_shifts.Load<uint>((min((min(_227, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _243 = _204 >> 26u;
            float _247 = 0.5f + float((_204 >> 13u) & 8191u);
            float _249 = 0.5f + float(8191u & _204);
            uint _250 = 76u + _237;
            float _258 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_250 < _237) ? 76u : _250), 2147483584u) >> 2u) * 4 + 0));
            uint _259 = 80u + _237;
            float _267 = asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_259 < _237) ? 80u : _259), 2147483584u) >> 2u) * 4 + 0));
            uint _268 = 40u + _237;
            uint _277 = 44u + _237;
            uint _286 = 48u + _237;
            float _295 = _267 + _267;
            float _296 = _258 + _258;
            float _297 = (-0.0f) - _295;
            float _299 = mad(_297, _247, 1.0f);
            float _301 = mad(_296, _249, -1.0f);
            float _304 = mad(asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_268 < _237) ? 40u : _268), 2147483584u) >> 2u) * 4 + 0)), _301, mad(_299, asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_277 < _237) ? 44u : _277), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_286 < _237) ? 48u : _286), 2147483584u) >> 2u) * 4 + 0))));
            uint _305 = 16u + _237;
            uint _313 = 20u + _237;
            uint _322 = 24u + _237;
            uint _331 = 28u + _237;
            uint _340 = 32u + _237;
            uint _348 = 36u + _237;
            float _357 = _304 * _205;
            bool _359 = _205 == 0.0f;
            float _361 = ((_304 == 0.0f) || _359) ? 0.0f : _357;
            float _364 = mad(asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_305 < _237) ? 16u : _305), 2147483584u) >> 2u) * 4 + 0)), _301, mad(_299, asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_313 < _237) ? 20u : _313), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_322 < _237) ? 24u : _322), 2147483584u) >> 2u) * 4 + 0))));
            float _365 = mad(asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_331 < _237) ? 28u : _331), 2147483584u) >> 2u) * 4 + 0)), _301, mad(_299, asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_340 < _237) ? 32u : _340), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_228).Load<uint>((min(((_348 < _237) ? 36u : _348), 2147483584u) >> 2u) * 4 + 0))));
            float _369 = _364 * _205;
            float _372 = ((_364 == 0.0f) || _359) ? 0.0f : _369;
            float _373 = _365 * _205;
            float _376 = ((_365 == 0.0f) || _359) ? 0.0f : _373;
            float _379 = mad(0.0002441704273223876953125f, float((_212 >> 13u) & 8191u), -1.0f);
            float _382 = mad(0.0002441704273223876953125f, float(8191u & _212), -1.0f);
            uint _384 = 2147483647u & asuint(_379);
            float _387 = 1.0f - abs(_382);
            float _390 = _387 - abs(_379);
            float _392 = 1.0f - abs(_390);
            bool _395 = (0.0f < _392) || (0.0f > _392);
            float _396 = 1.0f / _392;
            float _401 = asfloat(_384) - asfloat(2147483647u & asuint(_382));
            float _409 = asfloat(_395 ? asuint(mad(asfloat(_395 ? asuint(_401) : 65535u), asfloat(_395 ? asuint(_396) : 0u), 1.0f)) : 65535u);
            float _410 = 0.785398185253143310546875f * _409;
            float _416 = asfloat(_395 ? asuint((_409 == 0.0f) ? 0.0f : _410) : 0u);
            float _417 = 0.15915493667125701904296875f * _416;
            float _421 = (-0.0f) - _392;
            float _428 = sqrt(mad(_421, _392, 2.0f));
            float _429 = (-0.0f) - trunc((_416 == 0.0f) ? 0.0f : _417);
            float _430 = mad(_416, 0.15915493667125701904296875f, _429);
            float _432 = _430 - round(_430);
            float _434 = (_430 == 0.0f) ? _430 : _432;
            float _435 = _434 * 6.283185482025146484375f;
            float _438 = abs(_434);
            float _441 = (_438 == 0.25f) ? 0.0f : cos(_435);
            float _443 = _428 * _392;
            float _447 = ((_428 == 0.0f) || (_392 == 0.0f)) ? 0.0f : _443;
            float _449 = mad(_421, _392, 1.0f);
            uint _451 = 4u & _243;
            float _454 = (_438 == 0.5f) ? 0.0f : sin(_435);
            bool _456 = 0u == _451;
            float _460 = (-0.0f) - abs(_441);
            float _461 = (0.0f > _382) ? _460 : asfloat(2147483647u & asuint(_441));
            float _464 = _461 * _447;
            bool _466 = _447 == 0.0f;
            float _468 = ((_461 == 0.0f) || _466) ? 0.0f : _464;
            uint _469 = asuint(_468);
            float _472 = (-0.0f) - abs(_454);
            float _473 = (0.0f > _379) ? _472 : asfloat(2147483647u & asuint(_454));
            float _476 = _473 * _447;
            float _479 = ((_473 == 0.0f) || _466) ? 0.0f : _476;
            uint _480 = asuint(_479);
            float _483 = (-0.0f) - abs(_449);
            float _484 = (0.0f > _390) ? _483 : asfloat(2147483647u & asuint(_449));
            uint _485 = asuint(_484);
            bool _486 = 50331648u == (117440512u & asuint(_202.z));
            uint _559;
            if (_456 ? (!_486) : true)
            {
                _559 = 0u;
            }
            else
            {
                float4 _504 = heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 128u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(_209);
                float _505 = _504.x;
                uint _516 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                bool _519 = (_516 >> 31u) != 0u;
                uint _524 = min((_519 ? 606783u : _516), 999999u);
                uint _529 = min(((_519 ? (_516 << 4u) : 0u) + 272u), 2147483584u) >> 2u;
                float4 _542 = asfloat(uint4(heap_ByteAddressBuffer(_524).Load<uint>(_529 * 4 + 0), heap_ByteAddressBuffer(_524).Load<uint>((_529 + 1u) * 4 + 0), heap_ByteAddressBuffer(_524).Load<uint>((_529 + 2u) * 4 + 0), heap_ByteAddressBuffer(_524).Load<uint>((_529 + 3u) * 4 + 0)));
                float _543 = _542.x;
                float _547 = _542.y - _543;
                float _550 = mad(_547, clamp(mad(_505, _542.z, _542.w), 0.0f, 1.0f), _543);
                uint _553 = asuint(_550) | asuint(_505);
                _559 = asuint(((_553 & 2147483647u) == 0u) ? asfloat(_553) : min(_550, _505));
            }
            float _570 = asfloat(((119u < _145) && (1u == (1u & _243))) ? ((_456 && _486) ? 1034147594u : 1017370378u) : _559);
            uint _636;
            uint _637;
            uint _638;
            if (0.0f == _570)
            {
                float _572 = _376 * _376;
                bool _573 = _376 == 0.0f;
                uint _583 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                bool _585 = (_583 >> 31u) != 0u;
                uint _589 = min((_585 ? 606783u : _583), 999999u);
                float _606 = rsqrt(mad(_361, _361, mad(_372, _372, _573 ? 0.0f : _572)));
                float _607 = _372 * _606;
                bool _609 = _606 == 0.0f;
                float _611 = ((_372 == 0.0f) || _609) ? 0.0f : _607;
                float _612 = _376 * _606;
                float _614 = (_573 || _609) ? 0.0f : _612;
                float _615 = _361 * _606;
                float _618 = ((_361 == 0.0f) || _609) ? 0.0f : _615;
                float _619 = (-0.0f) - asfloat(uint2(_595, heap_ByteAddressBuffer(_589).Load<uint>(((min(((_585 ? (_583 << 4u) : 0u) + 96u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y;
                float _620 = _611 * _619;
                bool _622 = _619 == 0.0f;
                float _626 = _614 * _619;
                float _631 = _618 * _619;
                _636 = asuint(((_611 == 0.0f) || _622) ? 0.0f : _620);
                _637 = asuint(((_614 == 0.0f) || _622) ? 0.0f : _626);
                _638 = asuint(((_618 == 0.0f) || _622) ? 0.0f : _631);
            }
            else
            {
                _636 = 0u;
                _637 = 0u;
                _638 = 0u;
            }
            uint _643 = min((((_113 + 896u) >> 5u) << 2u), 2147483584u);
            uint _648 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
            uint _649 = min(_648, 999999u);
            uint _658 = asuint(asfloat(view_shifts.Load<uint>((min((min(_648, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            float _661 = mad(_570, _484, _361);
            float _666 = mad(_570, _468, _372) + asfloat(_636);
            uint _667 = asuint(_666);
            float _669 = mad(_570, _479, _376) + asfloat(_637);
            uint _670 = asuint(_669);
            float _672 = _661 + asfloat(_638);
            uint _673 = asuint(_672);
            uint _674 = 1200u + _658;
            uint _683 = 1204u + _658;
            uint _692 = 1208u + _658;
            uint _701 = 1212u + _658;
            float _709 = asfloat(heap_ByteAddressBuffer(_649).Load<uint>((min(((_701 < _658) ? 1212u : _701), 2147483584u) >> 2u) * 4 + 0));
            uint _710 = 1292u + _658;
            uint _720 = asuint(mad(_709, _666, asfloat(heap_ByteAddressBuffer(_649).Load<uint>((min(((_674 < _658) ? 1200u : _674), 2147483584u) >> 2u) * 4 + 0))));
            uint _724 = asuint(mad(_709, _669, asfloat(heap_ByteAddressBuffer(_649).Load<uint>((min(((_683 < _658) ? 1204u : _683), 2147483584u) >> 2u) * 4 + 0))));
            uint _727;
            uint _733;
            _727 = 0u;
            _733 = asuint(mad(asfloat(heap_ByteAddressBuffer(_649).Load<uint>((min(((_710 < _658) ? 1292u : _710), 2147483584u) >> 2u) * 4 + 0)), _672, asfloat(heap_ByteAddressBuffer(_649).Load<uint>((min(((_692 < _658) ? 1208u : _692), 2147483584u) >> 2u) * 4 + 0))));
            bool _20328;
            bool _21650;
            uint _725 = 0u;
            uint _729 = _720;
            uint _731 = _724;
            float _735;
            float _738;
            float _741;
            bool _747;
            for (;;)
            {
                _735 = asfloat(_729);
                _738 = asfloat(_731);
                _741 = asfloat(_733);
                _747 = (abs(_735) > 1.0f) ? false : ((abs(_738) > 1.0f) ? false : (!(abs(_741) > 1.0f)));
                uint _776;
                if (_747)
                {
                    _776 = 0u;
                }
                else
                {
                    uint _752 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                    uint _753 = min(_752, 999999u);
                    uint _762 = asuint(asfloat(view_shifts.Load<uint>((min((min(_752, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _763 = 1836u + _762;
                    _776 = ((asuint(asfloat(heap_ByteAddressBuffer(_753).Load<uint>((min(((_763 < _762) ? 1836u : _763), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _727) ? 4294967295u : 0u;
                }
                if (4294967295u == _776)
                {
                    uint _728 = _727 + 1u;
                    uint _18670 = _728 << 4u;
                    uint _18671 = _18670 + 1200u;
                    uint _18672 = _18670 + 1292u;
                    uint _18677 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                    uint _18678 = min(_18677, 999999u);
                    uint _18687 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18677, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _18688 = _18671 + _18687;
                    uint _18696 = _18671 + 4u;
                    uint _18697 = _18696 + _18687;
                    uint _18705 = _18671 + 8u;
                    uint _18706 = _18705 + _18687;
                    uint _18714 = _18671 + 12u;
                    uint _18715 = _18714 + _18687;
                    float _18722 = asfloat(heap_ByteAddressBuffer(_18678).Load<uint>((min(((_18715 < _18687) ? _18714 : _18715), 2147483584u) >> 2u) * 4 + 0));
                    uint _18723 = _18672 + _18687;
                    uint _726 = _725 + 1u;
                    if (_726 < 4096u)
                    {
                        _725 = _726;
                        _727 = _728;
                        _729 = asuint(mad(_18722, _666, asfloat(heap_ByteAddressBuffer(_18678).Load<uint>((min(((_18688 < _18687) ? _18671 : _18688), 2147483584u) >> 2u) * 4 + 0))));
                        _731 = asuint(mad(_18722, _669, asfloat(heap_ByteAddressBuffer(_18678).Load<uint>((min(((_18697 < _18687) ? _18696 : _18697), 2147483584u) >> 2u) * 4 + 0))));
                        _733 = asuint(mad(asfloat(heap_ByteAddressBuffer(_18678).Load<uint>((min(((_18723 < _18687) ? _18672 : _18723), 2147483584u) >> 2u) * 4 + 0)), _672, asfloat(heap_ByteAddressBuffer(_18678).Load<uint>((min(((_18706 < _18687) ? _18705 : _18706), 2147483584u) >> 2u) * 4 + 0))));
                        continue;
                    }
                    else
                    {
                        _21650 = true;
                        _20328 = false;
                        break;
                    }
                }
                else
                {
                    _21650 = false;
                    _20328 = true;
                    break;
                }
            }
            bool _20326;
            uint _20596;
            uint _20606;
            uint _20616;
            uint _20626;
            uint _20636;
            uint _20646;
            uint _20656;
            uint _20666;
            uint _20676;
            uint _20686;
            uint _20696;
            uint _20706;
            uint _20716;
            uint _20726;
            uint _20736;
            uint _20746;
            if (_20328)
            {
                float _778 = mad(_738, 0.5f, 0.5f);
                float _780 = mad(_735, 0.5f, 0.5f);
                uint _781 = asuint(_780);
                float _782 = mad(_741, 0.5f, 0.5f);
                bool _783 = 1.0f < _778;
                bool _784 = 1.0f < _780;
                bool _785 = 1.0f < _782;
                uint _815;
                if (_783 ? false : (_784 ? false : (!_785)))
                {
                    _815 = 8u & _243;
                }
                else
                {
                    uint _797 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    bool _799 = (_797 >> 31u) != 0u;
                    uint _803 = min((_799 ? 606783u : _797), 999999u);
                    _815 = asuint(asfloat(uint2(_595, heap_ByteAddressBuffer(_803).Load<uint>(((min(((_799 ? (_797 << 4u) : 0u) + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                }
                uint _935;
                uint _936;
                if (_783 || (_784 || _785))
                {
                    _935 = _815;
                    _936 = _781;
                }
                else
                {
                    bool _818 = 0.0f <= _780;
                    bool _819 = 0.0f <= _778;
                    bool _820 = 0.0f <= _782;
                    bool _821 = 0u != _815;
                    uint _904;
                    uint _905;
                    if (_818 ? (_819 ? (_820 ? (!_821) : true) : true) : true)
                    {
                        _904 = _815;
                        _905 = _781;
                    }
                    else
                    {
                        uint _831 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                        uint _832 = min(_831, 999999u);
                        uint _841 = asuint(asfloat(view_shifts.Load<uint>((min((min(_831, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _842 = 1032u + _841;
                        uint _860 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        bool _862 = (_860 >> 31u) != 0u;
                        uint _866 = min((_862 ? 606783u : _860), 999999u);
                        float _873 = asfloat(heap_ByteAddressBuffer(_866).Load<uint>((min(((_862 ? (_860 << 4u) : 0u) + 160u), 2147483584u) >> 2u) * 4 + 0));
                        uint _876 = 1052u + (uint(int(float(_727))) << 4u);
                        uint _878 = _876 + _841;
                        float _885 = asfloat(heap_ByteAddressBuffer(_832).Load<uint>((min(((_878 < _841) ? _876 : _878), 2147483584u) >> 2u) * 4 + 0));
                        float _887 = 3.4641015529632568359375f * _873;
                        float _890 = (_873 == 0.0f) ? 0.0f : _887;
                        float _892 = 1.0f / float(asuint(asfloat(heap_ByteAddressBuffer(_832).Load<uint>((min(((_842 < _841) ? 1032u : _842), 2147483584u) >> 2u) * 4 + 0))));
                        float _893 = _890 * _885;
                        float _897 = ((_890 == 0.0f) || (_885 == 0.0f)) ? 0.0f : _893;
                        float _898 = _897 * _892;
                        _904 = asuint(((_897 == 0.0f) || (_892 == 0.0f)) ? 0.0f : _898);
                        _905 = asuint(_890);
                    }
                    uint _21648;
                    uint _21649;
                    if (_818 && (_819 && (_820 && _821)))
                    {
                        _21648 = _904;
                        _21649 = _905;
                    }
                    else
                    {
                        uint _917 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        bool _919 = (_917 >> 31u) != 0u;
                        uint _923 = min((_919 ? 606783u : _917), 999999u);
                        _21648 = asuint(asfloat(uint2(_595, heap_ByteAddressBuffer(_923).Load<uint>(((min(((_919 ? (_917 << 4u) : 0u) + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                        _21649 = _905;
                    }
                    _935 = _21648;
                    _936 = _21649;
                }
                float _937 = _666 * _666;
                uint _944 = min((((_113 + 608u) >> 5u) << 2u), 2147483584u);
                uint _948 = min((((_81 + 448u) >> 5u) << 2u), 2147483584u);
                uint _953 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                bool _955 = (_953 >> 31u) != 0u;
                uint _959 = min((_955 ? 606783u : _953), 999999u);
                uint _971 = asuint(asfloat(uint3(_595, _595, heap_ByteAddressBuffer(_959).Load<uint>(((min(((_955 ? (_953 << 4u) : 0u) + 112u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z);
                uint _976 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                uint _977 = min(_976, 999999u);
                uint _986 = asuint(asfloat(view_shifts.Load<uint>((min((min(_976, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                uint _987 = 1992u + _986;
                float _995 = asfloat(heap_ByteAddressBuffer(_977).Load<uint>((min(((_987 < _986) ? 1992u : _987), 2147483584u) >> 2u) * 4 + 0));
                uint _1001 = (_667 >> 23u) & 255u;
                bool _1007 = _1001 == 255u;
                bool _1008 = (_667 & 8388607u) == 0u;
                uint _1015 = _1007 ? 9u : ((_1001 == 0u) ? (_1008 ? 6u : 7u) : 8u);
                uint _1024 = ((!_1008) && _1007) ? uint((_667 & 4194304u) != 0u) : (((_667 >> 31u) != 0u) ? (11u - _1015) : _1015);
                bool _1027 = ((3u >> _1024) & 1u) != 0u;
                uint _1029 = (_670 >> 23u) & 255u;
                bool _1033 = _1029 == 255u;
                bool _1034 = (_670 & 8388607u) == 0u;
                uint _1039 = _1033 ? 9u : ((_1029 == 0u) ? (_1034 ? 6u : 7u) : 8u);
                uint _1046 = ((!_1034) && _1033) ? uint((_670 & 4194304u) != 0u) : (((_670 >> 31u) != 0u) ? (11u - _1039) : _1039);
                bool _1049 = ((3u >> _1046) & 1u) != 0u;
                uint _1051 = (_673 >> 23u) & 255u;
                bool _1055 = _1051 == 255u;
                bool _1056 = (_673 & 8388607u) == 0u;
                uint _1061 = _1055 ? 9u : ((_1051 == 0u) ? (_1056 ? 6u : 7u) : 8u);
                uint _1068 = ((!_1056) && _1055) ? uint((_673 & 4194304u) != 0u) : (((_673 >> 31u) != 0u) ? (11u - _1061) : _1061);
                bool _1071 = ((3u >> _1068) & 1u) != 0u;
                float _1072 = mad(_672, _672, mad(_669, _669, (_666 == 0.0f) ? 0.0f : _937));
                uint _1074 = (0.0f <= asfloat(_935)) ? _935 : 1176256512u;
                float _1076 = sqrt(_1072);
                bool _1079 = _1076 > abs(_995);
                uint _4742;
                uint _4743;
                uint _4744;
                uint _4745;
                uint _4746;
                uint _4747;
                uint _4748;
                uint _4749;
                uint _4750;
                uint _4751;
                uint _4752;
                uint _4753;
                uint _4754;
                uint _4755;
                bool _20330;
                bool _21658;
                if (_1079)
                {
                    uint _21454;
                    uint _21460;
                    uint _21466;
                    uint _21472;
                    uint _21478;
                    uint _21484;
                    uint _21490;
                    uint _21496;
                    uint _21502;
                    uint _21508;
                    uint _21514;
                    uint _21520;
                    uint _21526;
                    uint _21532;
                    bool _21657;
                    bool _21697;
                    if (_1027 || (_1049 || _1071))
                    {
                        _21454 = 31u;
                        _21460 = 0u;
                        _21466 = 4294967295u;
                        _21472 = 4294967295u;
                        _21478 = 0u;
                        _21484 = 0u;
                        _21490 = 4294967295u;
                        _21496 = 3212836864u;
                        _21502 = 0u;
                        _21508 = 0u;
                        _21514 = 0u;
                        _21520 = _1074;
                        _21526 = 0u;
                        _21532 = 4294967295u;
                        _21657 = _21650;
                        _21697 = true;
                    }
                    else
                    {
                        uint _21453;
                        uint _21459;
                        uint _21465;
                        uint _21471;
                        uint _21477;
                        uint _21483;
                        uint _21489;
                        uint _21495;
                        uint _21501;
                        uint _21507;
                        uint _21513;
                        uint _21519;
                        uint _21525;
                        uint _21531;
                        bool _21656;
                        bool _21696;
                        if ((((516u >> _1046) & 1u) != 0u) || ((((516u >> _1024) & 1u) != 0u) || (((516u >> _1068) & 1u) != 0u)))
                        {
                            _21453 = 31u;
                            _21459 = 0u;
                            _21465 = 4294967295u;
                            _21471 = 4294967295u;
                            _21477 = 0u;
                            _21483 = 0u;
                            _21489 = 4294967295u;
                            _21495 = 3212836864u;
                            _21501 = 0u;
                            _21507 = 0u;
                            _21513 = 0u;
                            _21519 = _1074;
                            _21525 = 0u;
                            _21531 = 4294967295u;
                            _21656 = _21650;
                            _21696 = true;
                        }
                        else
                        {
                            uint _1095 = (_480 >> 23u) & 255u;
                            bool _1099 = _1095 == 255u;
                            bool _1100 = (_480 & 8388607u) == 0u;
                            uint _1105 = _1099 ? 9u : ((_1095 == 0u) ? (_1100 ? 6u : 7u) : 8u);
                            uint _1112 = ((!_1100) && _1099) ? uint((_480 & 4194304u) != 0u) : (((_480 >> 31u) != 0u) ? (11u - _1105) : _1105);
                            uint _1117 = (_469 >> 23u) & 255u;
                            bool _1121 = _1117 == 255u;
                            bool _1122 = (_469 & 8388607u) == 0u;
                            uint _1127 = _1121 ? 9u : ((_1117 == 0u) ? (_1122 ? 6u : 7u) : 8u);
                            uint _1134 = ((!_1122) && _1121) ? uint((_469 & 4194304u) != 0u) : (((_469 >> 31u) != 0u) ? (11u - _1127) : _1127);
                            uint _1139 = (_485 >> 23u) & 255u;
                            bool _1143 = _1139 == 255u;
                            bool _1144 = (_485 & 8388607u) == 0u;
                            uint _1149 = _1143 ? 9u : ((_1139 == 0u) ? (_1144 ? 6u : 7u) : 8u);
                            uint _1156 = ((!_1144) && _1143) ? uint((_485 & 4194304u) != 0u) : (((_485 >> 31u) != 0u) ? (11u - _1149) : _1149);
                            uint _21452;
                            uint _21458;
                            uint _21464;
                            uint _21470;
                            uint _21476;
                            uint _21482;
                            uint _21488;
                            uint _21494;
                            uint _21500;
                            uint _21506;
                            uint _21512;
                            uint _21518;
                            uint _21524;
                            uint _21530;
                            bool _21655;
                            bool _21695;
                            if ((((3u >> _1112) & 1u) != 0u) || ((((3u >> _1134) & 1u) != 0u) || (((3u >> _1156) & 1u) != 0u)))
                            {
                                _21452 = 31u;
                                _21458 = 0u;
                                _21464 = 4294967295u;
                                _21470 = 4294967295u;
                                _21476 = 0u;
                                _21482 = 0u;
                                _21488 = 4294967295u;
                                _21494 = 3212836864u;
                                _21500 = 0u;
                                _21506 = 0u;
                                _21512 = 0u;
                                _21518 = _1074;
                                _21524 = 0u;
                                _21530 = 4294967295u;
                                _21655 = _21650;
                                _21695 = true;
                            }
                            else
                            {
                                uint _21451;
                                uint _21457;
                                uint _21463;
                                uint _21469;
                                uint _21475;
                                uint _21481;
                                uint _21487;
                                uint _21493;
                                uint _21499;
                                uint _21505;
                                uint _21511;
                                uint _21517;
                                uint _21523;
                                uint _21529;
                                bool _21654;
                                bool _21694;
                                if ((((516u >> _1112) & 1u) != 0u) || ((((516u >> _1134) & 1u) != 0u) || (((516u >> _1156) & 1u) != 0u)))
                                {
                                    _21451 = 31u;
                                    _21457 = 0u;
                                    _21463 = 4294967295u;
                                    _21469 = 4294967295u;
                                    _21475 = 0u;
                                    _21481 = 0u;
                                    _21487 = 4294967295u;
                                    _21493 = 3212836864u;
                                    _21499 = 0u;
                                    _21505 = 0u;
                                    _21511 = 0u;
                                    _21517 = _1074;
                                    _21523 = 0u;
                                    _21529 = 4294967295u;
                                    _21654 = _21650;
                                    _21694 = true;
                                }
                                else
                                {
                                    uint _1173 = _115 & 65535u;
                                    // The root load (header +48, console 0x7f0) is the constant 1: a host query decides an empty structure.
                                    bool _1228 = true;
                                    // Site 1's committed hit's fields, which the code after X reads (0 on a miss).

                                    uint _q1_contribution = 0u;
                                    uint _q1_instance_index = 0u;
                                    uint _q1_geometry = 0u;
                                    uint _q1_primitive = 0u;
                                    uint _4296;
                                    uint _4297;
                                    uint _4298;
                                    uint _4299;
                                    uint _4300;
                                    uint _4301;
                                    uint _4302;
                                    uint _4303;
                                    uint _4304;
                                    uint _4305;
                                    bool _20332;
                                    bool _21653;
                                    if (_1228)
                                    {
                                        // Site 1 (console E 0x8a8, X 0x1680): structure view 0 (scene0), the ray at E: origin P + 1e-4 dir
                                        // (v22 v23 v24, 0x878-0x888), direction v7 v8 v9, t min 0, t max v28.
                                        float _1237 = mad(9.9999997473787516355514526367188e-05f, _484, _672);
                                        float _1239 = mad(9.9999997473787516355514526367188e-05f, _479, _669);
                                        float _1240 = mad(9.9999997473787516355514526367188e-05f, _468, _666);
                                        float _q1_tmax = asfloat(_1074);
                                        bool _q1_traced = (0.0f <= _q1_tmax) && (!isnan(_1240)) && (!isnan(_1239)) && (!isnan(_1237)) && (!isnan(_468)) && (!isnan(_479)) && (!isnan(_484));
                                        if (_q1_traced)
                                        {
                                            RayDesc _q1_ray = {float3(_1240, _1239, _1237), 0.0f, float3(_468, _479, _484), _q1_tmax};
                                            // site 1
                                            _q1.TraceRayInline(scene0, RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 218u, _q1_ray);
                                        }
                                        // The body's accumulators, their values at E: v25 the nearest bit-9 t, v32 its instance.
                                        uint _1270 = 1176256512u;
                                        uint _1284 = 31u;
                                        // The candidate body (console C 0x12a0, J 0x1464), every lane at its own candidate: t v50; the instance's
                                        // fields through s[40:41] (the wave's s63) and the triangle's through v26 are the candidate's.
                                        // v18, the walk's iteration count (0 at E).
                                        uint _q1_count = 0u;
                                        for (;;)
                                        {
                                            bool _q1_more = false;
                                            if (_q1_traced)
                                            {
                                                _q1_more = _q1.Proceed();
                                            }
                                            if (!_q1_more)
                                            {
                                                break;
                                            }
                                            // The title's stop: a pass counted (0x8b8, 0xfd4), the walk left where the count has
                                            // reached the cap s52 (`v_cmp_le_u32 s52, v18` at 0x159c).
                                            _q1_count += 1u;
                                            if (_971 <= _q1_count)
                                            {
                                                _q1.Abort();
                                                break;
                                            }
                                            float _3767 = _q1.CandidateTriangleRayT();
                                            uint _3767u = asuint(_3767);
                                            uint _3849 = _q1.CandidateInstanceContributionToHitGroupIndex(); // instance +52
                                            uint _3951 = (_q1.CandidateGeometryIndex() << 8u) >> 8u; // instance +60 the base 0, triangle +48 >> 8
                                            uint _3953i = (16777215u & asuint(asfloat(_3849))) + _3951;
                                            uint _3978_o = _3953i * 116u;
                                            uint _3978_l = asuint(asfloat(table_lists.Load<uint>((_944 >> 2u) * 4 + 0)));
                                            uint _3978_s = asuint(asfloat(view_shifts.Load<uint>((min((min(_3978_l, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _3978_a = _3978_o + _3978_s;
                                            uint _3978 = asuint(asfloat(heap_ByteAddressBuffer(min(_3978_l, 999999u)).Load<uint>((min(((_3978_a < _3978_s) ? _3978_o : _3978_a), 2147483584u) >> 2u) * 4 + 0)));

                                            // The record's bits (0x1358): 0x1000, 0x800 or any of 0x3c000 reject; else bit 9 rejects and keeps the nearest
                                            // such t in v25 with its instance's +48 & 1023 in v32 (0x13dc), and a candidate with none of them commits.
                                            uint _4051 = 0u;
                                            if ((0u == (4096u & _3978)) && (0u == (2048u & _3978)) && (0u == (245760u & _3978)))
                                            {
                                                bool _3992 = !(1u == (1u & (_3978 >> 9u)));
                                                if (!((_3767 < asfloat(_1270)) ? _3992 : true))
                                                {
                                                    _1270 = _3767u;
                                                    _1284 = 1023u & asuint(asfloat(_q1.CandidateInstanceID())); // instance +48
                                                }
                                                _4051 = _3992 ? 4294967295u : 0u;
                                            }
                                            // J (0x1464): v54 -1 commits the candidate.
                                            if (4294967295u == _4051)
                                            {
                                                _q1.CommitNonOpaqueTriangleHit();
                                            }
                                        }
                                        {
                                            // At X (0x1680): v30 triangle and v31 instance 1 on a hit, 0 on a miss; v28 the committed t, else t max;
                                            // v17 the hit kind, v27 v29 the barycentrics, else 0; v18 the loop's count, which the cap test after X
                                            // (0x16c0) reads; v25, v32.
                                            bool _q1_hit = false;
                                            float _q1_t = 0.0f;
                                            bool _q1_front = false;
                                            float2 _q1_bary = 0.0f.xx;
                                            if (_q1_traced)
                                            {
                                                _q1_hit = _q1.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                                _q1_t = _q1.CommittedRayT();
                                                _q1_front = false;
                                                _q1_bary = 0.0f.xx;
                                                _q1_contribution = 0u;
                                                _q1_instance_index = 0u;
                                                _q1_geometry = 0u;
                                                _q1_primitive = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (_q1_hit)
                                                {
                                                    _q1_front = _q1.CommittedTriangleFrontFace();
                                                    _q1_bary = _q1.CommittedTriangleBarycentrics();
                                                    _q1_contribution = _q1.CommittedInstanceContributionToHitGroupIndex();
                                                    _q1_instance_index = _q1.CommittedInstanceIndex();
                                                    _q1_geometry = _q1.CommittedGeometryIndex() << 8u;
                                                    _q1_primitive = _q1.CommittedPrimitiveIndex();
                                                }
                                            }
                                            _4296 = _q1_hit ? (_q1_front ? 254u : 255u) : 0u;
                                            _4297 = _q1_count;
                                            _4298 = _1270;
                                            _4299 = _q1_hit ? asuint(_q1_bary.x) : 0u;
                                            _4300 = _q1_hit ? asuint(_q1_t) : _1074;
                                            _4301 = _q1_hit ? asuint(_q1_bary.y) : 0u;
                                            _4302 = uint(_q1_hit);
                                            _4303 = uint(_q1_hit);
                                            _4304 = _1284;
                                            _4305 = 0u;
                                            _21653 = _21650;
                                            _20332 = true;
                                        }
                                    }
                                    else
                                    {
                                        _4296 = 0u;
                                        _4297 = 0u;
                                        _4298 = 1176256512u;
                                        _4299 = 0u;
                                        _4300 = _1074;
                                        _4301 = 0u;
                                        _4302 = 0u;
                                        _4303 = 0u;
                                        _4304 = 31u;
                                        _4305 = 0u;
                                        _21653 = _21650;
                                        _20332 = true;
                                    }
                                    uint _21450;
                                    uint _21456;
                                    uint _21462;
                                    uint _21468;
                                    uint _21474;
                                    uint _21480;
                                    uint _21486;
                                    uint _21492;
                                    uint _21498;
                                    uint _21504;
                                    uint _21510;
                                    uint _21516;
                                    uint _21522;
                                    uint _21528;
                                    bool _21693;
                                    if (_20332)
                                    {
                                        float _4307 = asfloat(_4300);
                                        uint _4310 = (asfloat(_4298) <= _4307) ? _4304 : 31u;
                                        bool _4313 = 0u != _4302;
                                        bool _4315 = _971 <= _4297;
                                        bool _4316 = 0u != (_4313 ? ((4u > (4u & _4302)) ? 1u : 2u) : 0u);
                                        bool _4317 = !_4316;
                                        uint _21449;
                                        uint _21461;
                                        uint _21467;
                                        uint _21473;
                                        uint _21479;
                                        uint _21485;
                                        uint _21491;
                                        uint _21497;
                                        uint _21503;
                                        uint _21509;
                                        uint _21515;
                                        uint _21521;
                                        uint _21527;
                                        if (_4315 ? false : _4317)
                                        {
                                            _21449 = _4310;
                                            _21461 = 4294967295u;
                                            _21467 = 4294967295u;
                                            _21473 = 0u;
                                            _21479 = 0u;
                                            _21485 = 4294967295u;
                                            _21491 = 3212836864u;
                                            _21497 = 0u;
                                            _21503 = 0u;
                                            _21509 = 0u;
                                            _21515 = _4300;
                                            _21521 = _4305;
                                            _21527 = 4294967295u;
                                        }
                                        else
                                        {
                                            uint _4320 = _114 & 4294967040u;
                                            uint64_t _4323 = uint64_t(_4303 >> 3u) << 6ull;
                                            uint _4324 = uint(_4323);
                                            uint _4327 = _4324 + _4320;
                                            bool _4328 = _4327 < _4324;
                                            uint _4331 = (_1173 & 255u) + uint(_4323 >> 32ull);
                                            bool _4334 = 0u != _4303;
                                            uint _4335 = 52u | _4327;
                                            uint _4338 = ((_4331 + uint(_4315 ? _4328 : (_4316 && _4328))) & 255u) << 16u;
                                            uint _4370 = _q1_contribution; // instance +52 (0x172c)
                                            bool _4375 = _4313 ? (!_4334) : true;
                                            bool _4376 = _4316 ? _4375 : true;
                                            uint _4473;
                                            if (_4315 ? _4375 : _4376)
                                            {
                                                _4473 = 0u;
                                            }
                                            else
                                            {
                                                uint _4378 = 60u | _4327;
                                                uint _4412 = 0u; // instance +60 (0x1758): the base 0
                                                uint64_t _4416 = uint64_t(_4302 >> 3u) << 6ull;
                                                uint64_t _4421 = uint64_t(asuint(asfloat(_4412))) << 8ull;
                                                uint _4422 = uint(_4421);
                                                uint _4425 = _4422 + uint(_4416);
                                                bool _4428 = _4313 && (_4334 && (_4425 < _4422));
                                                uint _4434 = 48u | _4425;
                                                _4473 = asuint(asfloat(_q1_geometry)) >> 8u; // triangle +48 (0x178c): the geometry index << 8
                                            }
                                            uint _4571;
                                            if (_4315 || _4376)
                                            {
                                                _4571 = _4315 ? 1023u : 0u;
                                            }
                                            else
                                            {
                                                uint _4477 = 60u | _4327;
                                                uint _4511 = 0u; // instance +60 (0x17d4): the base 0
                                                uint64_t _4515 = uint64_t(_4302 >> 3u) << 6ull;
                                                uint64_t _4520 = uint64_t(asuint(asfloat(_4511))) << 8ull;
                                                uint _4521 = uint(_4520);
                                                uint _4524 = _4521 + uint(_4515);
                                                uint _4532 = 48u | _4524;
                                                _4571 = asuint(asfloat(_q1_geometry)) >> 8u; // triangle +48 (0x1808): the geometry index << 8
                                            }
                                            uint _4572 = 7u & _4302;
                                            uint _4725;
                                            uint _4726;
                                            uint _4727;
                                            uint _4729;
                                            if (_4315 || _4317)
                                            {
                                                _4725 = 4294967295u;
                                                _4726 = 4294967295u;
                                                _4727 = 3212836864u;
                                                _4729 = 0u;
                                            }
                                            else
                                            {
                                                uint _4574 = _4320 | 112u;
                                                uint _4575 = _4574 + _4324;
                                                uint _4613 = _q1_instance_index; // instance +112 (0x1850)
                                                uint _4720;
                                                if (_4375)
                                                {
                                                    _4720 = 4294967295u;
                                                }
                                                else
                                                {
                                                    uint _4617 = 60u | _4327;
                                                    uint _4653 = 0u; // instance +60 (0x1884): the base 0
                                                    uint _4659 = (_4313 && (_4334 && (2u > _4572))) ? ((_4572 << 2u) + 52u) : 52u;
                                                    uint64_t _4661 = uint64_t(_4302 >> 3u) << 6ull;
                                                    uint64_t _4666 = uint64_t(asuint(asfloat(_4653))) << 8ull;
                                                    uint _4670 = _4659 + uint(_4661);
                                                    uint _4676 = _4670 + uint(_4666);
                                                    _4720 = asuint(asfloat(_q1_primitive)); // triangle +52 / +56 by kind (0x18c4): the primitive index
                                                }
                                                float _4722 = 9.9999997473787516355514526367188e-05f + _4307;
                                                _4725 = 65535u & asuint(asfloat(_4613));
                                                _4726 = _4720;
                                                _4727 = asuint(_4722);
                                                _4729 = uint(254u == _4296);
                                            }
                                            _21449 = _4310;
                                            _21461 = _4571;
                                            _21467 = _4725;
                                            _21473 = _4301;
                                            _21479 = 1u;
                                            _21485 = _4726;
                                            _21491 = _4727;
                                            _21497 = _4729;
                                            _21503 = _4299;
                                            _21509 = 1u;
                                            _21515 = _4300;
                                            _21521 = _4305;
                                            _21527 = _4473 + (16777215u & asuint(asfloat(_4370)));
                                        }
                                        _21450 = _21449;
                                        _21456 = 0u;
                                        _21462 = _21461;
                                        _21468 = _21467;
                                        _21474 = _21473;
                                        _21480 = _21479;
                                        _21486 = _21485;
                                        _21492 = _21491;
                                        _21498 = _21497;
                                        _21504 = _21503;
                                        _21510 = _21509;
                                        _21516 = _21515;
                                        _21522 = _21521;
                                        _21528 = _21527;
                                        _21693 = true;
                                    }
                                    else
                                    {
                                        _21450 = _595;
                                        _21456 = _595;
                                        _21462 = _595;
                                        _21468 = _595;
                                        _21474 = _595;
                                        _21480 = _595;
                                        _21486 = _595;
                                        _21492 = _595;
                                        _21498 = _595;
                                        _21504 = _595;
                                        _21510 = _595;
                                        _21516 = _595;
                                        _21522 = _595;
                                        _21528 = _595;
                                        _21693 = false;
                                    }
                                    _21451 = _21450;
                                    _21457 = _21456;
                                    _21463 = _21462;
                                    _21469 = _21468;
                                    _21475 = _21474;
                                    _21481 = _21480;
                                    _21487 = _21486;
                                    _21493 = _21492;
                                    _21499 = _21498;
                                    _21505 = _21504;
                                    _21511 = _21510;
                                    _21517 = _21516;
                                    _21523 = _21522;
                                    _21529 = _21528;
                                    _21654 = _21653;
                                    _21694 = _21693;
                                }
                                _21452 = _21451;
                                _21458 = _21457;
                                _21464 = _21463;
                                _21470 = _21469;
                                _21476 = _21475;
                                _21482 = _21481;
                                _21488 = _21487;
                                _21494 = _21493;
                                _21500 = _21499;
                                _21506 = _21505;
                                _21512 = _21511;
                                _21518 = _21517;
                                _21524 = _21523;
                                _21530 = _21529;
                                _21655 = _21654;
                                _21695 = _21694;
                            }
                            _21453 = _21452;
                            _21459 = _21458;
                            _21465 = _21464;
                            _21471 = _21470;
                            _21477 = _21476;
                            _21483 = _21482;
                            _21489 = _21488;
                            _21495 = _21494;
                            _21501 = _21500;
                            _21507 = _21506;
                            _21513 = _21512;
                            _21519 = _21518;
                            _21525 = _21524;
                            _21531 = _21530;
                            _21656 = _21655;
                            _21696 = _21695;
                        }
                        _21454 = _21453;
                        _21460 = _21459;
                        _21466 = _21465;
                        _21472 = _21471;
                        _21478 = _21477;
                        _21484 = _21483;
                        _21490 = _21489;
                        _21496 = _21495;
                        _21502 = _21501;
                        _21508 = _21507;
                        _21514 = _21513;
                        _21520 = _21519;
                        _21526 = _21525;
                        _21532 = _21531;
                        _21657 = _21656;
                        _21697 = _21696;
                    }
                    _4742 = _21454;
                    _4743 = _21460;
                    _4744 = _21466;
                    _4745 = _21472;
                    _4746 = _21478;
                    _4747 = _21484;
                    _4748 = _21490;
                    _4749 = _21496;
                    _4750 = _21502;
                    _4751 = _21508;
                    _4752 = _21514;
                    _4753 = _21520;
                    _4754 = _21526;
                    _4755 = _21532;
                    _21658 = _21657;
                    _20330 = _21697;
                }
                else
                {
                    _4742 = _935;
                    _4743 = asuint(_1076);
                    _4744 = _936;
                    _4745 = asuint(_1072);
                    _4746 = _733;
                    _4747 = asuint(_778);
                    _4748 = asuint(_447);
                    _4749 = _384;
                    _4750 = asuint(_661);
                    _4751 = 0u;
                    _4752 = 0u;
                    _4753 = _1074;
                    _4754 = 0u;
                    _4755 = 0u;
                    _21658 = _21650;
                    _20330 = true;
                }
                uint _20595;
                uint _20605;
                uint _20615;
                uint _20625;
                uint _20635;
                uint _20645;
                uint _20655;
                uint _20665;
                uint _20675;
                uint _20685;
                uint _20695;
                uint _20705;
                uint _20715;
                uint _20725;
                uint _20735;
                uint _20745;
                bool _21691;
                if (_20330)
                {
                    uint _11802;
                    uint _11803;
                    uint _11804;
                    uint _11805;
                    uint _11806;
                    uint _11807;
                    uint _11808;
                    uint _11809;
                    uint _11810;
                    uint _11811;
                    uint _11812;
                    uint _11813;
                    uint _11814;
                    uint _11815;
                    uint _11816;
                    uint _11817;
                    bool _20348;
                    bool _21672;
                    if (_1079)
                    {
                        _11802 = _4742;
                        _11803 = _4743;
                        _11804 = _4744;
                        _11805 = _4745;
                        _11806 = _4746;
                        _11807 = _4747;
                        _11808 = _4748;
                        _11809 = _4749;
                        _11810 = _4750;
                        _11811 = _4751;
                        _11812 = _4752;
                        _11813 = 0u;
                        _11814 = _4753;
                        _11815 = 0u;
                        _11816 = _4754;
                        _11817 = _4755;
                        _21672 = _21658;
                        _20348 = true;
                    }
                    else
                    {
                        uint _20942;
                        uint _20950;
                        uint _20958;
                        uint _20966;
                        uint _20974;
                        uint _20982;
                        uint _20990;
                        uint _20998;
                        uint _21006;
                        uint _21014;
                        uint _21022;
                        uint _21030;
                        uint _21038;
                        uint _21046;
                        uint _21054;
                        uint _21062;
                        bool _21671;
                        bool _21708;
                        if (_1027 || (_1049 || _1071))
                        {
                            _20942 = 31u;
                            _20950 = 0u;
                            _20958 = 4294967295u;
                            _20966 = 4294967295u;
                            _20974 = 0u;
                            _20982 = 0u;
                            _20990 = 4294967295u;
                            _20998 = 3212836864u;
                            _21006 = 0u;
                            _21014 = 0u;
                            _21022 = 0u;
                            _21030 = 0u;
                            _21038 = _4753;
                            _21046 = 0u;
                            _21054 = _4754;
                            _21062 = 4294967295u;
                            _21671 = _21658;
                            _21708 = true;
                        }
                        else
                        {
                            uint _20941;
                            uint _20949;
                            uint _20957;
                            uint _20965;
                            uint _20973;
                            uint _20981;
                            uint _20989;
                            uint _20997;
                            uint _21005;
                            uint _21013;
                            uint _21021;
                            uint _21029;
                            uint _21037;
                            uint _21045;
                            uint _21053;
                            uint _21061;
                            bool _21670;
                            bool _21707;
                            if ((((516u >> _1046) & 1u) != 0u) || ((((516u >> _1024) & 1u) != 0u) || (((516u >> _1068) & 1u) != 0u)))
                            {
                                _20941 = 31u;
                                _20949 = 0u;
                                _20957 = 4294967295u;
                                _20965 = 4294967295u;
                                _20973 = 0u;
                                _20981 = 0u;
                                _20989 = 4294967295u;
                                _20997 = 3212836864u;
                                _21005 = 0u;
                                _21013 = 0u;
                                _21021 = 0u;
                                _21029 = 0u;
                                _21037 = _4753;
                                _21045 = 0u;
                                _21053 = _4754;
                                _21061 = 4294967295u;
                                _21670 = _21658;
                                _21707 = true;
                            }
                            else
                            {
                                uint _4770 = (_480 >> 23u) & 255u;
                                bool _4774 = _4770 == 255u;
                                bool _4775 = (_480 & 8388607u) == 0u;
                                uint _4780 = _4774 ? 9u : ((_4770 == 0u) ? (_4775 ? 6u : 7u) : 8u);
                                uint _4787 = ((!_4775) && _4774) ? uint((_480 & 4194304u) != 0u) : (((_480 >> 31u) != 0u) ? (11u - _4780) : _4780);
                                uint _4792 = (_469 >> 23u) & 255u;
                                bool _4796 = _4792 == 255u;
                                bool _4797 = (_469 & 8388607u) == 0u;
                                uint _4802 = _4796 ? 9u : ((_4792 == 0u) ? (_4797 ? 6u : 7u) : 8u);
                                uint _4809 = ((!_4797) && _4796) ? uint((_469 & 4194304u) != 0u) : (((_469 >> 31u) != 0u) ? (11u - _4802) : _4802);
                                uint _4814 = (_485 >> 23u) & 255u;
                                bool _4818 = _4814 == 255u;
                                bool _4819 = (_485 & 8388607u) == 0u;
                                uint _4824 = _4818 ? 9u : ((_4814 == 0u) ? (_4819 ? 6u : 7u) : 8u);
                                uint _4831 = ((!_4819) && _4818) ? uint((_485 & 4194304u) != 0u) : (((_485 >> 31u) != 0u) ? (11u - _4824) : _4824);
                                uint _20940;
                                uint _20948;
                                uint _20956;
                                uint _20964;
                                uint _20972;
                                uint _20980;
                                uint _20988;
                                uint _20996;
                                uint _21004;
                                uint _21012;
                                uint _21020;
                                uint _21028;
                                uint _21036;
                                uint _21044;
                                uint _21052;
                                uint _21060;
                                bool _21669;
                                bool _21706;
                                if ((((3u >> _4787) & 1u) != 0u) || ((((3u >> _4809) & 1u) != 0u) || (((3u >> _4831) & 1u) != 0u)))
                                {
                                    _20940 = 31u;
                                    _20948 = 0u;
                                    _20956 = 4294967295u;
                                    _20964 = 4294967295u;
                                    _20972 = 0u;
                                    _20980 = 0u;
                                    _20988 = 4294967295u;
                                    _20996 = 3212836864u;
                                    _21004 = 0u;
                                    _21012 = 0u;
                                    _21020 = 0u;
                                    _21028 = 0u;
                                    _21036 = _4753;
                                    _21044 = 0u;
                                    _21052 = _4754;
                                    _21060 = 4294967295u;
                                    _21669 = _21658;
                                    _21706 = true;
                                }
                                else
                                {
                                    uint _20939;
                                    uint _20947;
                                    uint _20955;
                                    uint _20963;
                                    uint _20971;
                                    uint _20979;
                                    uint _20987;
                                    uint _20995;
                                    uint _21003;
                                    uint _21011;
                                    uint _21019;
                                    uint _21027;
                                    uint _21035;
                                    uint _21043;
                                    uint _21051;
                                    uint _21059;
                                    bool _21668;
                                    bool _21705;
                                    if ((((516u >> _4787) & 1u) != 0u) || ((((516u >> _4809) & 1u) != 0u) || (((516u >> _4831) & 1u) != 0u)))
                                    {
                                        _20939 = 31u;
                                        _20947 = 0u;
                                        _20955 = 4294967295u;
                                        _20963 = 4294967295u;
                                        _20971 = 0u;
                                        _20979 = 0u;
                                        _20987 = 4294967295u;
                                        _20995 = 3212836864u;
                                        _21003 = 0u;
                                        _21011 = 0u;
                                        _21019 = 0u;
                                        _21027 = 0u;
                                        _21035 = _4753;
                                        _21043 = 0u;
                                        _21051 = _4754;
                                        _21059 = 4294967295u;
                                        _21668 = _21658;
                                        _21705 = true;
                                    }
                                    else
                                    {
                                        uint _4854 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u));
                                        float _4855 = mad(9.9999997473787516355514526367188e-05f, _468, _666);
                                        float _4856 = mad(9.9999997473787516355514526367188e-05f, _479, _669);
                                        float _4857 = mad(9.9999997473787516355514526367188e-05f, _484, _672);
                                        uint _4858 = _119.y & 65535u;
                                        uint64_t _4863 = (uint64_t(_120) | (uint64_t(_4858) << 32ull)) >> 8ull;
                                        uint _4864 = uint(_4863);
                                        uint _4866 = uint(_4863 >> 32ull);
                                        // The root load (header +48, console 0x1b20) is the constant 1.
                                        bool _4910 = true;
                                        // The committed hit's fields of sites 2 and 3, which the code after the pair reads (0 on a miss).

                                        uint _p23_contribution = 0u;
                                        uint _p23_instance_index = 0u;
                                        uint _p23_geometry = 0u;
                                        uint _p23_primitive = 0u;
                                        uint _8187;
                                        uint _8188;
                                        uint _8189;
                                        uint _8190;
                                        uint _8191;
                                        uint _8192;
                                        uint _8193;
                                        uint _8194;
                                        uint _8195;
                                        uint _8196;
                                        uint _8197;
                                        uint _8198;
                                        uint _8199;
                                        uint _8200;
                                        uint _8201;
                                        bool _20350;
                                        bool _21661;
                                        if (_4910)
                                        {
                                            // Site 2 (console E 0x1ba8, X 0x2ac0): structure view 1 (scene1), the ray at E: origin P + 1e-4 dir
                                            // (v18 v19 v20), direction v7 v8 v9, t min 0, t max v37.
                                            float _q2_tmax = asfloat(_4753);
                                            bool _q2_traced = (0.0f <= _q2_tmax) && (!isnan(_4855)) && (!isnan(_4856)) && (!isnan(_4857)) && (!isnan(_468)) && (!isnan(_479)) && (!isnan(_484));
                                            if (_q2_traced)
                                            {
                                                RayDesc _q2_ray = {float3(_4855, _4856, _4857), 0.0f, float3(_468, _479, _484), _q2_tmax};
                                                // site 2
                                                _q2.TraceRayInline(scene1, RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 218u, _q2_ray);
                                            }
                                            // The body's accumulators, their values at E: v23 the least 0x1000 t, v24 the nearest 0x3c000 t, v40 its
                                            // packed word, v26 the nearest bit-9 t, v39 its instance, v30 the nearest 0x800 t, v32 its instance + 1.
                                            uint _4937 = 1176256512u;
                                            uint _4939 = 1176256512u;
                                            uint _4967 = 0u;
                                            uint _4941 = 1176256512u;
                                            uint _4965 = 31u;
                                            uint _4947 = 1176256512u;
                                            uint _4951 = 0u;
                                            // The candidate body (console C 0x25a0, J 0x288c), every lane at its own candidate: t v54; the instance's
                                            // fields through the wave's s62 and the triangle's through v36 are the candidate's.
                                            // v22, the walk's iteration count (0 at E).
                                            uint _q2_count = 0u;
                                            for (;;)
                                            {
                                                bool _q2_more = false;
                                                if (_q2_traced)
                                                {
                                                    _q2_more = _q2.Proceed();
                                                }
                                                if (!_q2_more)
                                                {
                                                    break;
                                                }
                                                // The title's stop: a pass counted (0x1bb8, 0x22d4), the walk left where the count has reached the
                                                // cap s52 (`v_cmp_le_u32 s52, v22` at 0x29c4).
                                                _q2_count += 1u;
                                                if (_971 <= _q2_count)
                                                {
                                                    _q2.Abort();
                                                    break;
                                                }
                                                float _7428 = _q2.CandidateTriangleRayT();
                                                uint _7428u = asuint(_7428);
                                                uint _7508 = _q2.CandidateInstanceContributionToHitGroupIndex(); // instance +52
                                                uint _7610 = (_q2.CandidateGeometryIndex() << 8u) >> 8u; // instance +60 the base 0, triangle +48 >> 8
                                                uint _7612 = (16777215u & asuint(asfloat(_7508))) + _7610;
                                                uint _7637_o = _7612 * 116u;
                                                uint _7637_l = asuint(asfloat(table_lists.Load<uint>((_944 >> 2u) * 4 + 0)));
                                                uint _7637_s = asuint(asfloat(view_shifts.Load<uint>((min((min(_7637_l, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _7637_a = _7637_o + _7637_s;
                                                uint _7637 = asuint(asfloat(heap_ByteAddressBuffer(min(_7637_l, 999999u)).Load<uint>((min(((_7637_a < _7637_s) ? _7637_o : _7637_a), 2147483584u) >> 2u) * 4 + 0)));

                                                // The record's bits (0x2654), first match: 0x1000 rejects and keeps the least t in v23; 0x800 rejects and keeps
                                                // the nearest t in v30 with its instance's +48 & 1023, + 1, in v32 (0x282c); any of 0x3c000 rejects, sets bit 31
                                                // of v40 from bit 0x20000 and keeps the nearest t in v24 and, with 0x20000 clear, v40 = bit 31 | the record index
                                                // | the primitive index << 15 | 0x4000 (0x27b0); bit 9 rejects and keeps the nearest t in v26 with its instance's
                                                // +48 & 1023 in v39 (0x26d8); a candidate with none of them commits.
                                                bool _7639 = 0u == (4096u & _7637);
                                                uint _4940 = _4939;
                                                uint _4942 = _4941;
                                                uint _4948 = _4947;
                                                uint _4952 = _4951;
                                                uint _4966 = _4965;
                                                uint _4968 = _4967;
                                                uint _7913 = 0u;
                                                if (_7639)
                                                {
                                                    if (0u == (2048u & _7637))
                                                    {
                                                        uint _7642 = 245760u & _7637;
                                                        if (0u == _7642)
                                                        {
                                                            bool _7649 = !(1u == (1u & (_7637 >> 9u)));
                                                            if (!((_7428 < asfloat(_4941)) ? _7649 : true))
                                                            {
                                                                _4966 = 1023u & asuint(asfloat(_q2.CandidateInstanceID())); // instance +48
                                                                _4942 = _7428u;
                                                            }
                                                            _7913 = _7649 ? 4294967295u : 0u;
                                                        }
                                                        else
                                                        {
                                                            uint _7699 = 131072u & _7637;
                                                            uint _7702 = (_7699 << 14u) | _4967;
                                                            _4968 = _7702;
                                                            if (_7428 < asfloat(_4939))
                                                            {
                                                                if (0u == _7699)
                                                                {
                                                                    uint _7819 = _q2.CandidatePrimitiveIndex(); // instance +60 the base 0, triangle +52 / +56 by kind
                                                                    _4968 = (((_7702 & 2147483648u) | _7612) | (2147450880u & (_7819 << 15u))) | 16384u;
                                                                }
                                                                _4940 = _7428u;
                                                            }
                                                        }
                                                    }
                                                    else
                                                    {
                                                        if (_7428 < asfloat(_4947))
                                                        {
                                                            _4952 = 1u + (1023u & asuint(asfloat(_q2.CandidateInstanceID()))); // instance +48
                                                            _4948 = _7428u;
                                                        }
                                                    }
                                                }
                                                uint _7906 = _4937 | _7428u;
                                                _4937 = (!_7639) ? asuint(((_7906 & 2147483647u) == 0u) ? asfloat(_7906) : min(asfloat(_4937), _7428)) : _4937;
                                                _4939 = _4940;
                                                _4941 = _4942;
                                                _4947 = _4948;
                                                _4951 = _4952;
                                                _4965 = _4966;
                                                _4967 = _4968;
                                                // J (0x288c): v62 -1 commits the candidate.
                                                if (4294967295u == _7913)
                                                {
                                                    _q2.CommitNonOpaqueTriangleHit();
                                                }
                                            }
                                            {
                                                // At X (0x2ac0): v33 triangle and v35 instance 1 on a hit, 0 on a miss; v37 the committed t, else t max;
                                                // v29 the hit kind, v31 v34 the barycentrics, else 0; v22 the loop's count, which the cap test after the
                                                // pair (0x39fc) reads; the accumulators.
                                                bool _q2_hit = false;
                                                float _q2_t = 0.0f;
                                                bool _q2_front = false;
                                                float2 _q2_bary = 0.0f.xx;
                                                if (_q2_traced)
                                                {
                                                    _q2_hit = _q2.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                                    _q2_t = _q2.CommittedRayT();
                                                    _q2_front = false;
                                                    _q2_bary = 0.0f.xx;
                                                    _p23_contribution = 0u;
                                                    _p23_instance_index = 0u;
                                                    _p23_geometry = 0u;
                                                    _p23_primitive = 0u;
                                                    // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                    [branch] if (_q2_hit)
                                                    {
                                                        _q2_front = _q2.CommittedTriangleFrontFace();
                                                        _q2_bary = _q2.CommittedTriangleBarycentrics();
                                                        _p23_contribution = _q2.CommittedInstanceContributionToHitGroupIndex();
                                                        _p23_instance_index = _q2.CommittedInstanceIndex();
                                                        _p23_geometry = _q2.CommittedGeometryIndex() << 8u;
                                                        _p23_primitive = _q2.CommittedPrimitiveIndex();
                                                    }
                                                }
                                                _8187 = _q2_count;
                                                _8188 = _4937;
                                                _8189 = _4939;
                                                _8190 = _4941;
                                                _8191 = _q2_hit ? (_q2_front ? 254u : 255u) : 0u;
                                                _8192 = _4947;
                                                _8193 = _q2_hit ? asuint(_q2_bary.x) : 0u;
                                                _8194 = _4951;
                                                _8195 = uint(_q2_hit);
                                                _8196 = _q2_hit ? asuint(_q2_bary.y) : 0u;
                                                _8197 = uint(_q2_hit);
                                                _8198 = _q2_hit ? asuint(_q2_t) : _4753;
                                                _8199 = _4965;
                                                _8200 = _4967;
                                                _8201 = 0u;
                                                _21661 = _21658;
                                                _20350 = true;
                                            }
                                        }
                                        else
                                        {
                                            _8187 = 0u;
                                            _8188 = 1176256512u;
                                            _8189 = 1176256512u;
                                            _8190 = 1176256512u;
                                            _8191 = 0u;
                                            _8192 = 1176256512u;
                                            _8193 = 0u;
                                            _8194 = 0u;
                                            _8195 = 0u;
                                            _8196 = 0u;
                                            _8197 = 0u;
                                            _8198 = _4753;
                                            _8199 = 31u;
                                            _8200 = 0u;
                                            _8201 = 0u;
                                            _21661 = _21658;
                                            _20350 = true;
                                        }
                                        uint _20938;
                                        uint _20946;
                                        uint _20954;
                                        uint _20962;
                                        uint _20970;
                                        uint _20978;
                                        uint _20986;
                                        uint _20994;
                                        uint _21002;
                                        uint _21010;
                                        uint _21018;
                                        uint _21026;
                                        uint _21034;
                                        uint _21042;
                                        uint _21050;
                                        uint _21058;
                                        bool _21667;
                                        bool _21704;
                                        if (_20350)
                                        {
                                            float _8203 = asfloat(_8198);
                                            uint _8205 = (asfloat(_8189) < _8203) ? _8200 : 0u;
                                            uint _8208 = (asfloat(_8190) <= _8203) ? _8199 : 31u;
                                            uint _11351;
                                            uint _11352;
                                            uint _11353;
                                            uint _11354;
                                            uint _11355;
                                            uint _11356;
                                            uint _11357;
                                            uint _11358;
                                            uint _11359;
                                            uint _11360;
                                            uint _11361;
                                            uint _11362;
                                            uint _11363;
                                            uint _11364;
                                            uint _11365;
                                            bool _20360;
                                            bool _21666;
                                            if (0u == _8195)
                                            {
                                                uint _8228;
                                                if (_995 <= 0.0f)
                                                {
                                                    _8228 = 0u;
                                                }
                                                else
                                                {
                                                    float _8211 = _4856 * _4856;
                                                    bool _8212 = _4856 == 0.0f;
                                                    float _8214 = _4856 * _479;
                                                    float _8221 = mad(_4857, _484, mad(_4855, _468, (_8212 || (_479 == 0.0f)) ? 0.0f : _8214));
                                                    float _8222 = (-0.0f) - mad(_4857, _4857, mad(_4855, _4855, _8212 ? 0.0f : _8211));
                                                    float _8226 = sqrt(mad(_8221, _8221, mad(_995, _995, _8222))) - _8221;
                                                    _8228 = asuint(_8226);
                                                }
                                                float _8230 = asfloat(_8228);
                                                float _8231 = asfloat(_4753) - _8230;
                                                uint _8232 = asuint(_8231);
                                                uint _21065;
                                                uint _21068;
                                                uint _21071;
                                                uint _21074;
                                                uint _21077;
                                                uint _21080;
                                                uint _21083;
                                                uint _21086;
                                                uint _21089;
                                                uint _21092;
                                                uint _21095;
                                                uint _21098;
                                                uint _21101;
                                                uint _21104;
                                                uint _21107;
                                                bool _21665;
                                                bool _21714;
                                                if (0.0f < _8231)
                                                {
                                                    uint _8234 = _115 & 65535u;
                                                    uint64_t _8239 = (uint64_t(_114) | (uint64_t(_8234) << 32ull)) >> 8ull;
                                                    uint _8240 = uint(_8239);
                                                    uint _8242 = uint(_8239 >> 32ull);
                                                    // The root load (header +48, console 0x2b6c) is the constant 1.
                                                    bool _8286 = true;
                                                    uint _21064;
                                                    uint _21067;
                                                    uint _21070;
                                                    uint _21073;
                                                    uint _21076;
                                                    uint _21079;
                                                    uint _21082;
                                                    uint _21085;
                                                    uint _21088;
                                                    uint _21091;
                                                    uint _21094;
                                                    uint _21097;
                                                    uint _21100;
                                                    uint _21103;
                                                    uint _21106;
                                                    bool _21664;
                                                    bool _21713;
                                                    if (_8286)
                                                    {
                                                        // Site 3 (console E 0x2be8, X 0x39a0): structure view 0 (scene0) again, on the lanes site 2 committed nothing,
                                                        // the ray at E: origin site 2's + v38 dir (v18 v19 v20), v38 where the ray leaves the sphere; direction v7 v8
                                                        // v9, t min 0, t max v25 = site 2's t max - v38.
                                                        float _8296 = 1.0f / _484;
                                                        uint _8297 = asuint(_8296);
                                                        float _8291 = mad(_8230, _468, _4855);
                                                        float _8292 = mad(_8230, _479, _4856);
                                                        float _8293 = mad(_8230, _484, _4857);
                                                        float _q3_tmax = asfloat(_8232);
                                                        bool _q3_traced = (0.0f <= _q3_tmax) && (!isnan(_8291)) && (!isnan(_8292)) && (!isnan(_8293)) && (!isnan(_468)) && (!isnan(_479)) && (!isnan(_484));
                                                        if (_q3_traced)
                                                        {
                                                            RayDesc _q3_ray = {float3(_8291, _8292, _8293), 0.0f, float3(_468, _479, _484), _q3_tmax};
                                                            // site 3
                                                            _q3.TraceRayInline(scene0, RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 218u, _q3_ray);
                                                        }
                                                        // The body's accumulators continue site 2's: v23, v30, v32.
                                                        uint _8316 = _8188;
                                                        uint _8322 = _8192;
                                                        uint _8326 = _8194;
                                                        // The candidate body (console C 0x35d0, J 0x378c), every lane at its own candidate: t v54; the instance's
                                                        // fields through the wave's s61 and the triangle's through v39 are the candidate's.
                                                        // v22 again, the walk's iteration count (0 at E: 0x2bd4).
                                                        uint _q3_count = 0u;
                                                        for (;;)
                                                        {
                                                            bool _q3_more = false;
                                                            if (_q3_traced)
                                                            {
                                                                _q3_more = _q3.Proceed();
                                                            }
                                                            if (!_q3_more)
                                                            {
                                                                break;
                                                            }
                                                            // The title's stop: a pass counted (0x2bf8, 0x3304), the walk left where the count has reached
                                                            // the cap s52 (`v_cmp_le_u32 s52, v22` at 0x38c4).
                                                            _q3_count += 1u;
                                                            if (_971 <= _q3_count)
                                                            {
                                                                _q3.Abort();
                                                                break;
                                                            }
                                                            float _10783 = _q3.CandidateTriangleRayT();
                                                            uint _10783u = asuint(_10783);
                                                            uint _10863 = _q3.CandidateInstanceContributionToHitGroupIndex(); // instance +52
                                                            uint _10965 = (_q3.CandidateGeometryIndex() << 8u) >> 8u; // instance +60 the base 0, triangle +48 >> 8
                                                            uint _10967i = (16777215u & asuint(asfloat(_10863))) + _10965;
                                                            uint _10991_o = _10967i * 116u;
                                                            uint _10991_l = asuint(asfloat(table_lists.Load<uint>((_944 >> 2u) * 4 + 0)));
                                                            uint _10991_s = asuint(asfloat(view_shifts.Load<uint>((min((min(_10991_l, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                            uint _10991_a = _10991_o + _10991_s;
                                                            uint _10991 = asuint(asfloat(heap_ByteAddressBuffer(min(_10991_l, 999999u)).Load<uint>((min(((_10991_a < _10991_s) ? _10991_o : _10991_a), 2147483584u) >> 2u) * 4 + 0)));

                                                            // The record's bits (0x3684), first match: 0x1000 rejects and keeps the least t in v23; 0x800 rejects and keeps
                                                            // the nearest t in v30 with its instance's +48 & 1023, + 1, in v32 (0x3744); any of 0x3c000 rejects; bit 9
                                                            // rejects; a candidate with none of them commits.
                                                            bool _10993 = 0u == (4096u & _10991);
                                                            uint _11056 = 0u;
                                                            if (_10993)
                                                            {
                                                                if (0u == (2048u & _10991))
                                                                {
                                                                    if (0u == (245760u & _10991))
                                                                    {
                                                                        _11056 = (0u == (512u & _10991)) ? 4294967295u : 0u;
                                                                    }
                                                                }
                                                                else
                                                                {
                                                                    if (_10783 < asfloat(_8322))
                                                                    {
                                                                        _8326 = 1u + (1023u & asuint(asfloat(_q3.CandidateInstanceID()))); // instance +48
                                                                        _8322 = _10783u;
                                                                    }
                                                                }
                                                            }
                                                            uint _11060 = _8316 | _10783u;
                                                            _8316 = (!_10993) ? asuint(((_11060 & 2147483647u) == 0u) ? asfloat(_11060) : min(asfloat(_8316), _10783)) : _8316;
                                                            // J (0x378c): v57 -1 commits the candidate.
                                                            if (4294967295u == _11056)
                                                            {
                                                                _q3.CommitNonOpaqueTriangleHit();
                                                            }
                                                        }
                                                        {
                                                            // At X (0x39a0): v33 triangle and v35 instance 1 on a hit, 0 on a miss; v25 the committed t, else t max;
                                                            // v29 the hit kind and v31 v34 the barycentrics, else site 2's (setup 3 does not set them); v22 the
                                                            // loop's count, which the cap test after the pair (0x39fc) reads; v23, v30, v32. The third value is the register the walk leaves holding 1 / dir z,
                                                            // as the translation gives it (read by nothing on these lanes).
                                                            bool _q3_hit = false;
                                                            float _q3_t = 0.0f;
                                                            bool _q3_front = false;
                                                            float2 _q3_bary = 0.0f.xx;
                                                            if (_q3_traced)
                                                            {
                                                                _q3_hit = _q3.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                                                _q3_t = _q3.CommittedRayT();
                                                                _q3_front = false;
                                                                _q3_bary = 0.0f.xx;
                                                                _p23_contribution = 0u;
                                                                _p23_instance_index = 0u;
                                                                _p23_geometry = 0u;
                                                                _p23_primitive = 0u;
                                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                                [branch] if (_q3_hit)
                                                                {
                                                                    _q3_front = _q3.CommittedTriangleFrontFace();
                                                                    _q3_bary = _q3.CommittedTriangleBarycentrics();
                                                                    _p23_contribution = _q3.CommittedInstanceContributionToHitGroupIndex();
                                                                    _p23_instance_index = _q3.CommittedInstanceIndex();
                                                                    _p23_geometry = _q3.CommittedGeometryIndex() << 8u;
                                                                    _p23_primitive = _q3.CommittedPrimitiveIndex();
                                                                }
                                                            }
                                                            _21064 = _q3_count;
                                                            _21067 = _8316;
                                                            _21070 = _8297;
                                                            _21073 = _q3_hit ? (_q3_front ? 254u : 255u) : _8191;
                                                            _21076 = _8322;
                                                            _21079 = _q3_hit ? asuint(_q3_bary.x) : _8193;
                                                            _21082 = _8326;
                                                            _21085 = uint(_q3_hit);
                                                            _21088 = _q3_hit ? asuint(_q3_bary.y) : _8196;
                                                            _21091 = uint(_q3_hit);
                                                            _21094 = _q3_hit ? asuint(_q3_t) : _8232;
                                                            _21097 = _8228;
                                                            _21100 = 1u;
                                                            _21103 = _8240;
                                                            _21106 = _8242;
                                                            _21664 = _21661;
                                                            _21713 = true;
                                                        }
                                                    }
                                                    else
                                                    {
                                                        _21064 = 0u;
                                                        _21067 = _8188;
                                                        _21070 = _4753;
                                                        _21073 = _8191;
                                                        _21076 = _8192;
                                                        _21079 = _8193;
                                                        _21082 = _8194;
                                                        _21085 = 0u;
                                                        _21088 = _8196;
                                                        _21091 = 0u;
                                                        _21094 = _8232;
                                                        _21097 = _8228;
                                                        _21100 = 1u;
                                                        _21103 = _8240;
                                                        _21106 = _8242;
                                                        _21664 = _21661;
                                                        _21713 = true;
                                                    }
                                                    _21065 = _21064;
                                                    _21068 = _21067;
                                                    _21071 = _21070;
                                                    _21074 = _21073;
                                                    _21077 = _21076;
                                                    _21080 = _21079;
                                                    _21083 = _21082;
                                                    _21086 = _21085;
                                                    _21089 = _21088;
                                                    _21092 = _21091;
                                                    _21095 = _21094;
                                                    _21098 = _21097;
                                                    _21101 = _21100;
                                                    _21104 = _21103;
                                                    _21107 = _21106;
                                                    _21665 = _21664;
                                                    _21714 = _21713;
                                                }
                                                else
                                                {
                                                    _21065 = _8187;
                                                    _21068 = _8188;
                                                    _21071 = _4753;
                                                    _21074 = _8191;
                                                    _21077 = _8192;
                                                    _21080 = _8193;
                                                    _21083 = _8194;
                                                    _21086 = _8195;
                                                    _21089 = _8196;
                                                    _21092 = _8197;
                                                    _21095 = _8198;
                                                    _21098 = _8228;
                                                    _21101 = 0u;
                                                    _21104 = _4864;
                                                    _21107 = _4866;
                                                    _21665 = _21661;
                                                    _21714 = true;
                                                }
                                                _11351 = _21065;
                                                _11352 = _21068;
                                                _11353 = _21071;
                                                _11354 = _21074;
                                                _11355 = _21077;
                                                _11356 = _21080;
                                                _11357 = _21083;
                                                _11358 = _21086;
                                                _11359 = _21089;
                                                _11360 = _21092;
                                                _11361 = _21095;
                                                _11362 = _21098;
                                                _11363 = _21101;
                                                _11364 = _21104;
                                                _11365 = _21107;
                                                _21666 = _21665;
                                                _20360 = _21714;
                                            }
                                            else
                                            {
                                                _11351 = _8187;
                                                _11352 = _8188;
                                                _11353 = _4753;
                                                _11354 = _8191;
                                                _11355 = _8192;
                                                _11356 = _8193;
                                                _11357 = _8194;
                                                _11358 = _8195;
                                                _11359 = _8196;
                                                _11360 = _8197;
                                                _11361 = _8198;
                                                _11362 = 0u;
                                                _11363 = 0u;
                                                _11364 = _4864;
                                                _11365 = _4866;
                                                _21666 = _21661;
                                                _20360 = true;
                                            }
                                            uint _20937;
                                            uint _20945;
                                            uint _20953;
                                            uint _20961;
                                            uint _20969;
                                            uint _20977;
                                            uint _20985;
                                            uint _20993;
                                            uint _21001;
                                            uint _21009;
                                            uint _21017;
                                            uint _21025;
                                            uint _21033;
                                            uint _21041;
                                            uint _21049;
                                            uint _21057;
                                            bool _21703;
                                            if (_20360)
                                            {
                                                float _11367 = asfloat(_11361);
                                                uint _11370 = uint(asfloat(_11352) <= _11367);
                                                bool _11373 = 0u != _11358;
                                                bool _11375 = _971 <= _11351;
                                                bool _11376 = 0u != (_11373 ? ((4u > (4u & _11358)) ? 1u : 2u) : 0u);
                                                bool _11377 = !_11376;
                                                uint _20936;
                                                uint _20944;
                                                uint _20952;
                                                uint _20960;
                                                uint _20968;
                                                uint _20976;
                                                uint _20984;
                                                uint _20992;
                                                uint _21000;
                                                uint _21008;
                                                uint _21016;
                                                uint _21024;
                                                uint _21032;
                                                uint _21040;
                                                uint _21048;
                                                uint _21056;
                                                if (_11375 ? false : _11377)
                                                {
                                                    _20936 = _8208;
                                                    _20944 = _8205;
                                                    _20952 = 4294967295u;
                                                    _20960 = 4294967295u;
                                                    _20968 = 0u;
                                                    _20976 = 0u;
                                                    _20984 = 4294967295u;
                                                    _20992 = 3212836864u;
                                                    _21000 = 0u;
                                                    _21008 = 0u;
                                                    _21016 = 0u;
                                                    _21024 = 0u;
                                                    _21032 = _11353;
                                                    _21040 = _11370;
                                                    _21048 = _11362;
                                                    _21056 = 4294967295u;
                                                }
                                                else
                                                {
                                                    uint64_t _11384 = (uint64_t(_11364) | (uint64_t(_11365) << 32ull)) << 8ull;
                                                    uint _11385 = uint(_11384);
                                                    uint64_t _11389 = uint64_t(_11360 >> 3u) << 6ull;
                                                    uint _11390 = uint(_11389);
                                                    uint _11394 = _11390 + _11385;
                                                    bool _11395 = _11394 < _11390;
                                                    uint _11398 = uint(_11389 >> 32ull) + (255u & uint(_11384 >> 32ull));
                                                    bool _11401 = 0u != _11360;
                                                    uint _11402 = 52u | _11394;
                                                    uint _11405 = ((_11398 + uint(_11375 ? _11395 : (_11376 && _11395))) & 255u) << 16u;
                                                    uint _11437 = _p23_contribution; // instance +52 (0x3a68)
                                                    bool _11442 = _11373 ? (!_11401) : true;
                                                    bool _11443 = _11376 ? _11442 : true;
                                                    uint _11540;
                                                    if (_11375 ? _11442 : _11443)
                                                    {
                                                        _11540 = 0u;
                                                    }
                                                    else
                                                    {
                                                        uint _11445 = 60u | _11394;
                                                        uint _11479 = 0u; // instance +60 (0x3a94): the base 0
                                                        uint64_t _11483 = uint64_t(_11358 >> 3u) << 6ull;
                                                        uint64_t _11488 = uint64_t(asuint(asfloat(_11479))) << 8ull;
                                                        uint _11489 = uint(_11488);
                                                        uint _11492 = _11489 + uint(_11483);
                                                        bool _11495 = _11373 && (_11401 && (_11492 < _11489));
                                                        uint _11501 = 48u | _11492;
                                                        _11540 = asuint(asfloat(_p23_geometry)) >> 8u; // triangle +48 (0x3ac8): the geometry index << 8
                                                    }
                                                    uint _11541 = _11540 + (16777215u & asuint(asfloat(_11437)));
                                                    uint _11638;
                                                    if (_11375 || _11443)
                                                    {
                                                        _11638 = _11375 ? 1023u : 0u;
                                                    }
                                                    else
                                                    {
                                                        uint _11544 = 60u | _11394;
                                                        uint _11578 = 0u; // instance +60 (0x3b10): the base 0
                                                        uint64_t _11582 = uint64_t(_11358 >> 3u) << 6ull;
                                                        uint64_t _11587 = uint64_t(asuint(asfloat(_11578))) << 8ull;
                                                        uint _11588 = uint(_11587);
                                                        uint _11591 = _11588 + uint(_11582);
                                                        uint _11599 = 48u | _11591;
                                                        _11638 = asuint(asfloat(_p23_geometry)) >> 8u; // triangle +48 (0x3b44): the geometry index << 8
                                                    }
                                                    uint _11639 = 7u & _11358;
                                                    uint _20935;
                                                    uint _20943;
                                                    uint _20951;
                                                    uint _20959;
                                                    uint _20967;
                                                    uint _20975;
                                                    uint _20983;
                                                    uint _20991;
                                                    uint _20999;
                                                    uint _21007;
                                                    uint _21023;
                                                    uint _21031;
                                                    uint _21039;
                                                    uint _21047;
                                                    uint _21055;
                                                    if (_11375 || _11377)
                                                    {
                                                        _20935 = _8208;
                                                        _20943 = _8205;
                                                        _20951 = _11638;
                                                        _20959 = 4294967295u;
                                                        _20967 = _11359;
                                                        _20975 = _11363;
                                                        _20983 = 4294967295u;
                                                        _20991 = 3212836864u;
                                                        _20999 = 0u;
                                                        _21007 = _11356;
                                                        _21023 = 0u;
                                                        _21031 = _11639;
                                                        _21039 = _11370;
                                                        _21047 = _11362;
                                                        _21055 = _11541;
                                                    }
                                                    else
                                                    {
                                                        uint _11641 = 112u | _11385;
                                                        uint _11642 = _11641 + _11390;
                                                        uint _11680 = _p23_instance_index; // instance +112 (0x3b90)
                                                        uint _11787;
                                                        if (_11442)
                                                        {
                                                            _11787 = 4294967295u;
                                                        }
                                                        else
                                                        {
                                                            uint _11684 = 60u | _11394;
                                                            uint _11719 = 0u; // instance +60 (0x3bc4): the base 0
                                                            uint64_t _11725 = uint64_t(_11358 >> 3u) << 6ull;
                                                            uint _11731 = (_11373 && (_11401 && (2u > _11639))) ? ((_11639 << 2u) + 52u) : 52u;
                                                            uint _11732 = _11731 + uint(_11725);
                                                            uint64_t _11739 = uint64_t(asuint(asfloat(_11719))) << 8ull;
                                                            uint _11743 = _11732 + uint(_11739);
                                                            _11787 = asuint(asfloat(_p23_primitive)); // triangle +52 / +56 by kind (0x3c04): the primitive index
                                                        }
                                                        float _11791 = 9.9999997473787516355514526367188e-05f + asfloat(_11362);
                                                        float _11794 = _11791 + _11367;
                                                        _20935 = _8208;
                                                        _20943 = _8205;
                                                        _20951 = _11638;
                                                        _20959 = 65535u & asuint(asfloat(_11680));
                                                        _20967 = _11359;
                                                        _20975 = _11363;
                                                        _20983 = _11787;
                                                        _20991 = asuint(_11794);
                                                        _20999 = uint(254u == _11354);
                                                        _21007 = _11356;
                                                        _21023 = (asfloat(_11355) <= _11367) ? _11357 : 0u;
                                                        _21031 = _11639;
                                                        _21039 = _11370;
                                                        _21047 = _11362;
                                                        _21055 = _11541;
                                                    }
                                                    _20936 = _20935;
                                                    _20944 = _20943;
                                                    _20952 = _20951;
                                                    _20960 = _20959;
                                                    _20968 = _20967;
                                                    _20976 = _20975;
                                                    _20984 = _20983;
                                                    _20992 = _20991;
                                                    _21000 = _20999;
                                                    _21008 = _21007;
                                                    _21016 = 1u;
                                                    _21024 = _21023;
                                                    _21032 = _21031;
                                                    _21040 = _21039;
                                                    _21048 = _21047;
                                                    _21056 = _21055;
                                                }
                                                _20937 = _20936;
                                                _20945 = _20944;
                                                _20953 = _20952;
                                                _20961 = _20960;
                                                _20969 = _20968;
                                                _20977 = _20976;
                                                _20985 = _20984;
                                                _20993 = _20992;
                                                _21001 = _21000;
                                                _21009 = _21008;
                                                _21017 = _21016;
                                                _21025 = _21024;
                                                _21033 = _21032;
                                                _21041 = _21040;
                                                _21049 = _21048;
                                                _21057 = _21056;
                                                _21703 = true;
                                            }
                                            else
                                            {
                                                _20937 = _595;
                                                _20945 = _595;
                                                _20953 = _595;
                                                _20961 = _595;
                                                _20969 = _595;
                                                _20977 = _595;
                                                _20985 = _595;
                                                _20993 = _595;
                                                _21001 = _595;
                                                _21009 = _595;
                                                _21017 = _595;
                                                _21025 = _595;
                                                _21033 = _595;
                                                _21041 = _595;
                                                _21049 = _595;
                                                _21057 = _595;
                                                _21703 = false;
                                            }
                                            _20938 = _20937;
                                            _20946 = _20945;
                                            _20954 = _20953;
                                            _20962 = _20961;
                                            _20970 = _20969;
                                            _20978 = _20977;
                                            _20986 = _20985;
                                            _20994 = _20993;
                                            _21002 = _21001;
                                            _21010 = _21009;
                                            _21018 = _21017;
                                            _21026 = _21025;
                                            _21034 = _21033;
                                            _21042 = _21041;
                                            _21050 = _21049;
                                            _21058 = _21057;
                                            _21667 = _21666;
                                            _21704 = _21703;
                                        }
                                        else
                                        {
                                            _20938 = _595;
                                            _20946 = _595;
                                            _20954 = _595;
                                            _20962 = _595;
                                            _20970 = _595;
                                            _20978 = _595;
                                            _20986 = _595;
                                            _20994 = _595;
                                            _21002 = _595;
                                            _21010 = _595;
                                            _21018 = _595;
                                            _21026 = _595;
                                            _21034 = _595;
                                            _21042 = _595;
                                            _21050 = _595;
                                            _21058 = _595;
                                            _21667 = _21661;
                                            _21704 = false;
                                        }
                                        _20939 = _20938;
                                        _20947 = _20946;
                                        _20955 = _20954;
                                        _20963 = _20962;
                                        _20971 = _20970;
                                        _20979 = _20978;
                                        _20987 = _20986;
                                        _20995 = _20994;
                                        _21003 = _21002;
                                        _21011 = _21010;
                                        _21019 = _21018;
                                        _21027 = _21026;
                                        _21035 = _21034;
                                        _21043 = _21042;
                                        _21051 = _21050;
                                        _21059 = _21058;
                                        _21668 = _21667;
                                        _21705 = _21704;
                                    }
                                    _20940 = _20939;
                                    _20948 = _20947;
                                    _20956 = _20955;
                                    _20964 = _20963;
                                    _20972 = _20971;
                                    _20980 = _20979;
                                    _20988 = _20987;
                                    _20996 = _20995;
                                    _21004 = _21003;
                                    _21012 = _21011;
                                    _21020 = _21019;
                                    _21028 = _21027;
                                    _21036 = _21035;
                                    _21044 = _21043;
                                    _21052 = _21051;
                                    _21060 = _21059;
                                    _21669 = _21668;
                                    _21706 = _21705;
                                }
                                _20941 = _20940;
                                _20949 = _20948;
                                _20957 = _20956;
                                _20965 = _20964;
                                _20973 = _20972;
                                _20981 = _20980;
                                _20989 = _20988;
                                _20997 = _20996;
                                _21005 = _21004;
                                _21013 = _21012;
                                _21021 = _21020;
                                _21029 = _21028;
                                _21037 = _21036;
                                _21045 = _21044;
                                _21053 = _21052;
                                _21061 = _21060;
                                _21670 = _21669;
                                _21707 = _21706;
                            }
                            _20942 = _20941;
                            _20950 = _20949;
                            _20958 = _20957;
                            _20966 = _20965;
                            _20974 = _20973;
                            _20982 = _20981;
                            _20990 = _20989;
                            _20998 = _20997;
                            _21006 = _21005;
                            _21014 = _21013;
                            _21022 = _21021;
                            _21030 = _21029;
                            _21038 = _21037;
                            _21046 = _21045;
                            _21054 = _21053;
                            _21062 = _21061;
                            _21671 = _21670;
                            _21708 = _21707;
                        }
                        _11802 = _20942;
                        _11803 = _20950;
                        _11804 = _20958;
                        _11805 = _20966;
                        _11806 = _20974;
                        _11807 = _20982;
                        _11808 = _20990;
                        _11809 = _20998;
                        _11810 = _21006;
                        _11811 = _21014;
                        _11812 = _21022;
                        _11813 = _21030;
                        _11814 = _21038;
                        _11815 = _21046;
                        _11816 = _21054;
                        _11817 = _21062;
                        _21672 = _21671;
                        _20348 = _21708;
                    }
                    uint _20594;
                    uint _20604;
                    uint _20614;
                    uint _20624;
                    uint _20634;
                    uint _20644;
                    uint _20654;
                    uint _20664;
                    uint _20674;
                    uint _20684;
                    uint _20694;
                    uint _20704;
                    uint _20714;
                    uint _20724;
                    uint _20734;
                    uint _20744;
                    bool _21690;
                    if (_20348)
                    {
                        bool _11818 = 0u == _11812;
                        bool _11819 = 1023u == _11804;
                        uint _14681;
                        uint _14682;
                        uint _14683;
                        uint _14684;
                        uint _14685;
                        bool _20373;
                        bool _21677;
                        if (_11818 ? false : (!_11819))
                        {
                            _14681 = _451;
                            _14682 = _11814;
                            _14683 = _11815;
                            _14684 = _11816;
                            _14685 = _11817;
                            _21677 = _21672;
                            _20373 = true;
                        }
                        else
                        {
                            uint _11827 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                            bool _11829 = (_11827 >> 31u) != 0u;
                            uint _11833 = min((_11829 ? 606783u : _11827), 999999u);
                            uint _11844 = asuint(asfloat(uint4(_595, _595, _595, heap_ByteAddressBuffer(_11833).Load<uint>(((min(((_11829 ? (_11827 << 4u) : 0u) + 64u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w);
                            uint _20846;
                            uint _20848;
                            uint _20850;
                            uint _20852;
                            uint _20854;
                            bool _21676;
                            bool _21720;
                            if (_456 ? false : true)
                            {
                                _20846 = _11844;
                                _20848 = 0u;
                                _20850 = _11815;
                                _20852 = _11816;
                                _20854 = _11817;
                                _21676 = _21672;
                                _21720 = true;
                            }
                            else
                            {
                                // The root load (header +48, console 0x3cb4) is the constant 1.
                                bool _11895 = true;
                                bool _11901 = !_11895;
                                uint _14609;
                                uint _14610;
                                uint _14611;
                                uint _14612;
                                uint _14613;
                                uint _14614;
                                bool _20375;
                                bool _21675;
                                if (_11818 ? _11901 : (_11819 ? _11901 : true))
                                {
                                    _14609 = 1176256512u;
                                    _14610 = 1176256512u;
                                    _14611 = 0u;
                                    _14612 = 0u;
                                    _14613 = _11816;
                                    _14614 = _11817;
                                    _21675 = _21672;
                                    _20375 = true;
                                }
                                else
                                {
                                    // The two values the walk leaves in registers it used (_14613, _14614) are read by nothing on these lanes;
                                    // they keep their values at E.
                                    // Site 4 (console E 0x3d38, X 0x4908): structure view 2 (scene2), the ray at E: origin P (v10 v12 v13),
                                    // direction v7 v8 v9, t min 0, t max v16 10000.0.
                                    bool _q4_traced = (!isnan(_666)) && (!isnan(_669)) && (!isnan(_672)) && (!isnan(_468)) && (!isnan(_479)) && (!isnan(_484));
                                    if (_q4_traced)
                                    {
                                        RayDesc _q4_ray = {float3(_666, _669, _672), 0.0f, float3(_468, _479, _484), 10000.0f};
                                        // site 4
                                        _q4.TraceRayInline(scene2, RAY_FLAG_FORCE_NON_OPAQUE, 255u, _q4_ray);
                                    }
                                    // The body's accumulator v28, the nearest front face's t: 10000.0 at E.
                                    uint _q4_front_min = 1176256512u;

                                    // v34, the walk's iteration count (0 at E).
                                    uint _q4_count = 0u;
                                    for (;;)
                                    {
                                        bool _q4_more = false;
                                        if (_q4_traced)
                                        {
                                            _q4_more = _q4.Proceed();
                                        }
                                        if (!_q4_more)
                                        {
                                            break;
                                        }
                                        // The title's stop: a pass counted (0x3d48, 0x4454), the walk left where the count has reached the cap s52
                                        // (`v_cmp_le_u32 s52, v34` at 0x482c).
                                        _q4_count += 1u;
                                        if (_971 <= _q4_count)
                                        {
                                            _q4.Abort();
                                            break;
                                        }
                                        // The candidate's code (console 0x46f0-0x4720): every candidate (FORCE_NON_OPAQUE); its t, and the hit kind from the
                                        // denominator's sign and the instance's winding, which the query's front face holds. A front face keeps the
                                        // least t in v28; a back face commits.
                                        float _q4_ct = _q4.CandidateTriangleRayT();
                                        uint _q4_or = _q4_front_min | asuint(_q4_ct);
                                        if (_q4.CandidateTriangleFrontFace())
                                        {
                                            _q4_front_min = asuint(((_q4_or & 2147483647u) == 0u) ? asfloat(_q4_or) : min(asfloat(_q4_front_min), _q4_ct));
                                        }
                                        else
                                        {
                                            _q4.CommitNonOpaqueTriangleHit();
                                        }
                                    }

                                    {
                                        // At X (0x4908): v35 the back-face triangle 1 on a hit, 0 on a miss; v16 its t, else 10000.0;
                                        // v34 the loop's count, which the cap test after X (0x490c) reads; v28.
                                        bool _q4_hit = false;
                                        float _q4_t = 0.0f;
                                        if (_q4_traced)
                                        {
                                            _q4_hit = _q4.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                            _q4_t = _q4.CommittedRayT();
                                        }
                                        _14609 = _q4_hit ? asuint(_q4_t) : 1176256512u;
                                        _14610 = _q4_front_min;
                                        _14611 = _q4_count;
                                        _14612 = uint(_q4_hit);
                                        _14613 = _11816;
                                        _14614 = _11817;
                                        _21675 = _21672;
                                        _20375 = true;
                                    }
                                }
                                uint _20845;
                                uint _20847;
                                uint _20849;
                                uint _20851;
                                uint _20853;
                                bool _21719;
                                if (_20375)
                                {
                                    bool _14615 = 0u != _14612;
                                    bool _14616 = _971 <= _14611;
                                    uint _14670;
                                    uint _14671;
                                    if (_14615 ? false : (!_14616))
                                    {
                                        _14670 = 0u;
                                        _14671 = 0u;
                                    }
                                    else
                                    {
                                        uint _14623 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                                        bool _14625 = (_14623 >> 31u) != 0u;
                                        uint _14628 = _14625 ? (_14623 << 4u) : 0u;
                                        uint _14629 = min((_14625 ? 606783u : _14623), 999999u);
                                        float4 _14638 = asfloat(uint4(_595, _595, _595, heap_ByteAddressBuffer(_14629).Load<uint>(((min((_14628 + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                        float _14639 = _14638.w;
                                        float _14650 = asfloat(_14609);
                                        float _14651 = asfloat(_14610);
                                        float _14653 = 0.001000000047497451305389404296875f - _14639;
                                        float _14655 = 0.001000000047497451305389404296875f + _14639;
                                        float _14656 = 0.001000000047497451305389404296875f - asfloat(uint4(_595, _595, _595, heap_ByteAddressBuffer(_14629).Load<uint>(((min((_14628 + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                        bool _14657 = _14653 < _14650;
                                        bool _14658 = _14655 > _14651;
                                        bool _14659 = _14650 >= _14656;
                                        bool _14666 = (_14650 < _14651) ? (_14657 ? (_14658 || _14659) : _14659) : (_14657 && _14658);
                                        _14670 = uint(_14615 ? _14659 : (_14616 && _14659));
                                        _14671 = (_14615 ? _14666 : (_14616 && _14666)) ? 4294967295u : 0u;
                                    }
                                    bool _14672 = 4294967295u == _14671;
                                    _20845 = _11844;
                                    _20847 = uint(_14672);
                                    _20849 = uint(_14672 && (0u != _14670));
                                    _20851 = _14613;
                                    _20853 = _14614;
                                    _21719 = true;
                                }
                                else
                                {
                                    _20845 = _595;
                                    _20847 = _595;
                                    _20849 = _595;
                                    _20851 = _595;
                                    _20853 = _595;
                                    _21719 = false;
                                }
                                _20846 = _20845;
                                _20848 = _20847;
                                _20850 = _20849;
                                _20852 = _20851;
                                _20854 = _20853;
                                _21676 = _21675;
                                _21720 = _21719;
                            }
                            _14681 = _20846;
                            _14682 = _20848;
                            _14683 = _20850;
                            _14684 = _20852;
                            _14685 = _20854;
                            _21677 = _21676;
                            _20373 = _21720;
                        }
                        uint _20593;
                        uint _20603;
                        uint _20613;
                        uint _20623;
                        uint _20633;
                        uint _20643;
                        uint _20653;
                        uint _20663;
                        uint _20673;
                        uint _20683;
                        uint _20693;
                        uint _20703;
                        uint _20713;
                        uint _20723;
                        uint _20733;
                        uint _20743;
                        bool _21689;
                        if (_20373)
                        {
                            uint _17544;
                            uint _17545;
                            bool _20385;
                            bool _21682;
                            if (_11818 || _11819)
                            {
                                _17544 = _14681;
                                _17545 = _14682;
                                _21682 = _21677;
                                _20385 = true;
                            }
                            else
                            {
                                uint _14687 = 16383u & _14685;
                                uint _14690 = _14687 * 116u;
                                uint _14695 = asuint(asfloat(table_lists.Load<uint>((_944 >> 2u) * 4 + 0)));
                                uint _14703 = asuint(asfloat(view_shifts.Load<uint>((min((min(_14695, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _14704 = _14690 + _14703;
                                uint _14707 = min(_14695, 999999u);
                                uint _14717 = (4290772992u > asuint(asfloat(heap_ByteAddressBuffer(_14707).Load<uint>((min(((_14704 < _14703) ? _14690 : _14704), 2147483584u) >> 2u) * 4 + 0)))) ? _14687 : 65535u;
                                uint _20764;
                                uint _20766;
                                bool _21681;
                                bool _21725;
                                if (0u == (_11807 | _14681))
                                {
                                    // The root load (header +48, console 0x4a2c) is the constant 1.
                                    bool _14768 = true;
                                    uint _17472;
                                    uint _17473;
                                    uint _17474;
                                    uint _17475;
                                    bool _20387;
                                    bool _21680;
                                    if (_14768)
                                    {
                                        // Site 5 (console E 0x4ab0, X 0x5680): structure view 2 (scene2), the ray at E: origin P (v10 v12 v13),
                                        // direction v7 v8 v9, t min 0, t max v28 10000.0.
                                        bool _q5_traced = (!isnan(_666)) && (!isnan(_669)) && (!isnan(_672)) && (!isnan(_468)) && (!isnan(_479)) && (!isnan(_484));
                                        if (_q5_traced)
                                        {
                                            RayDesc _q5_ray = {float3(_666, _669, _672), 0.0f, float3(_468, _479, _484), 10000.0f};
                                            // site 5
                                            _q5.TraceRayInline(scene2, RAY_FLAG_FORCE_NON_OPAQUE, 255u, _q5_ray);
                                        }
                                        // The body's accumulator v29, the nearest front face's t: 10000.0 at E.
                                        uint _q5_front_min = 1176256512u;

                                        // v37, the walk's iteration count (0 at E).
                                        uint _q5_count = 0u;
                                        for (;;)
                                        {
                                            bool _q5_more = false;
                                            if (_q5_traced)
                                            {
                                                _q5_more = _q5.Proceed();
                                            }
                                            if (!_q5_more)
                                            {
                                                break;
                                            }
                                            // The title's stop: a pass counted (0x4ac0, 0x51cc), the walk left where the count has reached the cap s52
                                            // (`v_cmp_le_u32 s52, v37` at 0x55a4).
                                            _q5_count += 1u;
                                            if (_971 <= _q5_count)
                                            {
                                                _q5.Abort();
                                                break;
                                            }
                                            // The candidate's code (console 0x5468-0x5498): every candidate (FORCE_NON_OPAQUE); its t, and the hit kind from the
                                            // denominator's sign and the instance's winding, which the query's front face holds. A front face keeps the
                                            // least t in v29; a back face commits.
                                            float _q5_ct = _q5.CandidateTriangleRayT();
                                            uint _q5_or = _q5_front_min | asuint(_q5_ct);
                                            if (_q5.CandidateTriangleFrontFace())
                                            {
                                                _q5_front_min = asuint(((_q5_or & 2147483647u) == 0u) ? asfloat(_q5_or) : min(asfloat(_q5_front_min), _q5_ct));
                                            }
                                            else
                                            {
                                                _q5.CommitNonOpaqueTriangleHit();
                                            }
                                        }

                                        {
                                            // At X (0x5680): v32 the back-face triangle 1 on a hit, 0 on a miss; v28 its t, else 10000.0;
                                            // v37 the loop's count, which the cap test after X (0x5684) reads; v29.
                                            bool _q5_hit = false;
                                            float _q5_t = 0.0f;
                                            if (_q5_traced)
                                            {
                                                _q5_hit = _q5.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                                _q5_t = _q5.CommittedRayT();
                                            }
                                            _17472 = _q5_hit ? asuint(_q5_t) : 1176256512u;
                                            _17473 = _q5_front_min;
                                            _17475 = _q5_count;
                                            _17474 = uint(_q5_hit);
                                            _21680 = _21677;
                                            _20387 = true;
                                        }
                                    }
                                    else
                                    {
                                        _17472 = 1176256512u;
                                        _17473 = 1176256512u;
                                        _17474 = 0u;
                                        _17475 = 0u;
                                        _21680 = _21677;
                                        _20387 = true;
                                    }
                                    uint _20763;
                                    uint _20765;
                                    bool _21724;
                                    if (_20387)
                                    {
                                        bool _17476 = 0u != _17474;
                                        bool _17477 = _971 <= _17475;
                                        uint _17541;
                                        if (_17476 ? false : (!_17477))
                                        {
                                            _17541 = 0u;
                                        }
                                        else
                                        {
                                            uint _17484 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                                            bool _17486 = (_17484 >> 31u) != 0u;
                                            uint _17490 = min((_17486 ? 606783u : _17484), 999999u);
                                            float4 _17499 = asfloat(uint4(_595, _595, _595, heap_ByteAddressBuffer(_17490).Load<uint>(((min(((_17486 ? (_17484 << 4u) : 0u) + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                            float _17500 = _17499.w;
                                            float _17501 = asfloat(_11809);
                                            float _17502 = _17501 - _17500;
                                            float _17503 = _17500 + _17501;
                                            float _17504 = asfloat(_17472);
                                            bool _17505 = _17502 < _17504;
                                            float _17506 = asfloat(_17473);
                                            bool _17507 = _17503 > _17506;
                                            bool _17508 = _17505 && _17507;
                                            uint _20767;
                                            if (_17476 ? _17508 : (_17477 ? _17508 : true))
                                            {
                                                _20767 = 4294967295u;
                                            }
                                            else
                                            {
                                                uint _17515 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                                                bool _17517 = (_17515 >> 31u) != 0u;
                                                uint _17521 = min((_17517 ? 606783u : _17515), 999999u);
                                                float _17533 = _17501 - asfloat(uint4(_595, _595, _595, heap_ByteAddressBuffer(_17521).Load<uint>(((min(((_17517 ? (_17515 << 4u) : 0u) + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                                bool _17535 = (_17504 < _17506) && (_17504 >= _17533);
                                                bool _17537 = _17505 ? (_17507 ? false : _17535) : _17535;
                                                _20767 = (_17476 ? _17537 : (_17477 && _17537)) ? 4294967295u : 0u;
                                            }
                                            _17541 = _20767;
                                        }
                                        _20763 = _14717;
                                        _20765 = uint(4294967295u == _17541);
                                        _21724 = true;
                                    }
                                    else
                                    {
                                        _20763 = _595;
                                        _20765 = _595;
                                        _21724 = false;
                                    }
                                    _20764 = _20763;
                                    _20766 = _20765;
                                    _21681 = _21680;
                                    _21725 = _21724;
                                }
                                else
                                {
                                    _20764 = _14717;
                                    _20766 = 0u;
                                    _21681 = _21677;
                                    _21725 = true;
                                }
                                _17544 = _20764;
                                _17545 = _20766;
                                _21682 = _21681;
                                _20385 = _21725;
                            }
                            uint _20592;
                            uint _20602;
                            uint _20612;
                            uint _20622;
                            uint _20632;
                            uint _20642;
                            uint _20652;
                            uint _20662;
                            uint _20672;
                            uint _20682;
                            uint _20692;
                            uint _20702;
                            uint _20712;
                            uint _20722;
                            uint _20732;
                            uint _20742;
                            bool _21688;
                            if (_20385)
                            {
                                uint _20591;
                                uint _20601;
                                uint _20611;
                                uint _20621;
                                uint _20631;
                                uint _20641;
                                uint _20651;
                                uint _20661;
                                uint _20671;
                                uint _20681;
                                uint _20691;
                                uint _20701;
                                uint _20711;
                                uint _20721;
                                uint _20731;
                                uint _20741;
                                bool _21687;
                                if (0u != _11812)
                                {
                                    uint _17550 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                    uint _17551 = min(_17550, 999999u);
                                    uint _17560 = asuint(asfloat(view_shifts.Load<uint>((min((min(_17550, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                    uint _17561 = 1588u + _17560;
                                    uint _17570 = 1592u + _17560;
                                    uint _17579 = 1596u + _17560;
                                    uint _17588 = 1600u + _17560;
                                    float _17596 = asfloat(heap_ByteAddressBuffer(_17551).Load<uint>((min(((_17588 < _17560) ? 1600u : _17588), 2147483584u) >> 2u) * 4 + 0));
                                    uint _17597 = 1680u + _17560;
                                    float _17606 = asfloat(_11809);
                                    float _17607 = mad(_17606, _468, _666);
                                    float _17608 = mad(_17606, _479, _669);
                                    float _17609 = mad(_17606, _484, _672);
                                    float _17610 = mad(-0.25f, _468, _17607);
                                    float _17612 = mad(-0.25f, _479, _17608);
                                    float _17613 = mad(-0.25f, _484, _17609);
                                    uint _17615 = asuint(mad(_17596, _17612, asfloat(heap_ByteAddressBuffer(_17551).Load<uint>((min(((_17570 < _17560) ? 1592u : _17570), 2147483584u) >> 2u) * 4 + 0))));
                                    uint _17617 = asuint(mad(asfloat(heap_ByteAddressBuffer(_17551).Load<uint>((min(((_17597 < _17560) ? 1680u : _17597), 2147483584u) >> 2u) * 4 + 0)), _17613, asfloat(heap_ByteAddressBuffer(_17551).Load<uint>((min(((_17579 < _17560) ? 1596u : _17579), 2147483584u) >> 2u) * 4 + 0))));
                                    uint _17619 = asuint(mad(_17596, _17610, asfloat(heap_ByteAddressBuffer(_17551).Load<uint>((min(((_17561 < _17560) ? 1588u : _17561), 2147483584u) >> 2u) * 4 + 0))));
                                    uint _17622;
                                    _17622 = 0u;
                                    bool _20397;
                                    bool _21683;
                                    uint _17620 = 0u;
                                    uint _17624 = _17617;
                                    uint _17626 = _17615;
                                    uint _17628 = _17619;
                                    float _17630;
                                    float _17633;
                                    float _17636;
                                    uint _17639;
                                    uint _17640;
                                    uint _17641;
                                    bool _17644;
                                    for (;;)
                                    {
                                        _17630 = asfloat(_17628);
                                        _17633 = asfloat(_17626);
                                        _17636 = asfloat(_17624);
                                        _17639 = 2147483647u & _17628;
                                        _17640 = 2147483647u & _17626;
                                        _17641 = 2147483647u & _17624;
                                        _17644 = (abs(_17630) >= 1.0f) ? false : ((abs(_17633) >= 1.0f) ? false : (!(abs(_17636) >= 1.0f)));
                                        uint _17673;
                                        if (_17644)
                                        {
                                            _17673 = 0u;
                                        }
                                        else
                                        {
                                            uint _17649 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                            uint _17650 = min(_17649, 999999u);
                                            uint _17659 = asuint(asfloat(view_shifts.Load<uint>((min((min(_17649, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _17660 = 1840u + _17659;
                                            _17673 = ((asuint(asfloat(heap_ByteAddressBuffer(_17650).Load<uint>((min(((_17660 < _17659) ? 1840u : _17660), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _17622) ? 4294967295u : 0u;
                                        }
                                        if (4294967295u == _17673)
                                        {
                                            uint _17623 = _17622 + 1u;
                                            uint _18605 = _17623 << 4u;
                                            uint _18606 = _18605 + 1588u;
                                            uint _18607 = _18605 + 1680u;
                                            uint _18612 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                            uint _18613 = min(_18612, 999999u);
                                            uint _18622 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18612, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _18623 = _18606 + _18622;
                                            uint _18631 = _18606 + 4u;
                                            uint _18632 = _18631 + _18622;
                                            uint _18640 = _18606 + 8u;
                                            uint _18641 = _18640 + _18622;
                                            uint _18649 = _18606 + 12u;
                                            uint _18650 = _18649 + _18622;
                                            float _18657 = asfloat(heap_ByteAddressBuffer(_18613).Load<uint>((min(((_18650 < _18622) ? _18649 : _18650), 2147483584u) >> 2u) * 4 + 0));
                                            uint _18658 = _18607 + _18622;
                                            uint _17621 = _17620 + 1u;
                                            if (_17621 < 4096u)
                                            {
                                                _17620 = _17621;
                                                _17622 = _17623;
                                                _17624 = asuint(mad(asfloat(heap_ByteAddressBuffer(_18613).Load<uint>((min(((_18658 < _18622) ? _18607 : _18658), 2147483584u) >> 2u) * 4 + 0)), _17613, asfloat(heap_ByteAddressBuffer(_18613).Load<uint>((min(((_18641 < _18622) ? _18640 : _18641), 2147483584u) >> 2u) * 4 + 0))));
                                                _17626 = asuint(mad(_18657, _17612, asfloat(heap_ByteAddressBuffer(_18613).Load<uint>((min(((_18632 < _18622) ? _18631 : _18632), 2147483584u) >> 2u) * 4 + 0))));
                                                _17628 = asuint(mad(_18657, _17610, asfloat(heap_ByteAddressBuffer(_18613).Load<uint>((min(((_18623 < _18622) ? _18606 : _18623), 2147483584u) >> 2u) * 4 + 0))));
                                                continue;
                                            }
                                            else
                                            {
                                                _21683 = true;
                                                _20397 = false;
                                                break;
                                            }
                                        }
                                        else
                                        {
                                            _21683 = false;
                                            _20397 = true;
                                            break;
                                        }
                                    }
                                    uint _20590;
                                    uint _20600;
                                    uint _20610;
                                    uint _20620;
                                    uint _20630;
                                    uint _20640;
                                    uint _20650;
                                    uint _20660;
                                    uint _20670;
                                    uint _20680;
                                    uint _20690;
                                    uint _20700;
                                    uint _20710;
                                    uint _20720;
                                    uint _20730;
                                    uint _20740;
                                    bool _21686;
                                    if (_20397)
                                    {
                                        if (!((1.0f < asfloat(_17639)) || ((1.0f < asfloat(_17640)) || (1.0f < asfloat(_17641)))))
                                        {
                                            uint _17687 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                            uint _17688 = min(_17687, 999999u);
                                            uint _17697 = asuint(asfloat(view_shifts.Load<uint>((min((min(_17687, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _17698 = 1420u + _17697;
                                            uint _17707 = asuint(asfloat(heap_ByteAddressBuffer(_17688).Load<uint>((min(((_17698 < _17697) ? 1420u : _17698), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _17708 = 1424u + _17697;
                                            uint _17717 = asuint(asfloat(heap_ByteAddressBuffer(_17688).Load<uint>((min(((_17708 < _17697) ? 1424u : _17708), 2147483584u) >> 2u) * 4 + 0)));
                                            float _17718 = mad(_17636, 0.5f, 0.5f);
                                            float _17719 = mad(_17630, 0.5f, 0.5f);
                                            float _17720 = float(_17717);
                                            float _17721 = float(_17707);
                                            float _17724 = _17720 * _17718;
                                            float _17728 = ((_17720 == 0.0f) || (_17718 == 0.0f)) ? 0.0f : _17724;
                                            float _17729 = mad(_17633, 0.5f, 0.5f);
                                            uint _17731 = uint(int(mad(_17720, _17718, -0.5f)));
                                            float _17733 = _17721 * _17729;
                                            bool _17734 = _17721 == 0.0f;
                                            float _17737 = (_17734 || (_17729 == 0.0f)) ? 0.0f : _17733;
                                            uint _17738 = uint(int(mad(_17721, _17719, -0.5f)));
                                            float _17739 = _17721 * _17719;
                                            float _17742 = (_17734 || (_17719 == 0.0f)) ? 0.0f : _17739;
                                            uint _17743 = uint(int(mad(_17721, _17729, -0.5f)));
                                            uint _17949;
                                            uint _17749;
                                            uint _17751;
                                            uint _17753;
                                            uint _17755;
                                            uint _17744 = 0u;
                                            uint _17746 = 0u;
                                            uint _17748 = 4294967295u;
                                            uint _17750 = 4294967295u;
                                            uint _17752 = 4294967295u;
                                            uint _17754 = 0u;
                                            bool _17757;
                                            uint _17758;
                                            bool _17759;
                                            bool _17760;
                                            bool _17762;
                                            for (;;)
                                            {
                                                _17757 = _17707 <= _17743;
                                                _17758 = (_17746 >> 2u) + _17738;
                                                _17759 = _17717 <= _17731;
                                                _17760 = _17707 <= _17758;
                                                _17762 = _17757 || (_17759 || _17760);
                                                uint _17818;
                                                uint _17819;
                                                uint _17820;
                                                uint _17821;
                                                if (_17762)
                                                {
                                                    _17818 = _17748;
                                                    _17819 = _17750;
                                                    _17820 = _17752;
                                                    _17821 = _17754;
                                                }
                                                else
                                                {
                                                    uint _20759;
                                                    uint _20760;
                                                    uint _20761;
                                                    uint _20762;
                                                    if (int(4294967295u) < int((_17731 | _17758) | _17743))
                                                    {
                                                        float _17767 = 0.5f - _17737;
                                                        float _17769 = 0.5f - _17742;
                                                        float _17770 = 0.5f - _17728;
                                                        float _17771 = _17767 + float(int(_17743));
                                                        float _17773 = _17769 + float(int(_17758));
                                                        float _17774 = _17771 * _17771;
                                                        bool _17775 = _17771 == 0.0f;
                                                        float _17777 = _17770 + float(int(_17731));
                                                        float _17780 = rsqrt(mad(_17777, _17777, mad(_17773, _17773, _17775 ? 0.0f : _17774)));
                                                        float _17781 = _17780 * _17771;
                                                        bool _17782 = _17780 == 0.0f;
                                                        float _17784 = (_17782 || _17775) ? 0.0f : _17781;
                                                        float _17785 = _17780 * _17773;
                                                        float _17789 = _17780 * _17777;
                                                        float _17793 = (-0.0f) - _479;
                                                        float _17794 = _17793 * _17784;
                                                        float _17799 = (-0.0f) - _468;
                                                        float _17801 = (-0.0f) - _484;
                                                        float _17803 = clamp(mad((_17782 || (_17777 == 0.0f)) ? 0.0f : _17789, _17801, mad(_17799, (_17782 || (_17773 == 0.0f)) ? 0.0f : _17785, ((_17793 == 0.0f) || (_17784 == 0.0f)) ? 0.0f : _17794)), 0.0f, 1.0f);
                                                        uint _17804 = asuint(_17803);
                                                        float _17805 = asfloat(_17754);
                                                        bool _17806 = _17803 > _17805;
                                                        _20759 = _17806 ? _17731 : _17748;
                                                        _20760 = _17806 ? _17743 : _17750;
                                                        _20761 = _17806 ? _17758 : _17752;
                                                        _20762 = asuint((((_17804 | _17754) & 2147483647u) == 0u) ? asfloat(_17804 & _17754) : max(_17803, _17805));
                                                    }
                                                    else
                                                    {
                                                        _20759 = _17748;
                                                        _20760 = _17750;
                                                        _20761 = _17752;
                                                        _20762 = _17754;
                                                    }
                                                    _17818 = _20759;
                                                    _17819 = _20760;
                                                    _17820 = _20761;
                                                    _17821 = _20762;
                                                }
                                                uint _17822 = 1u + _17731;
                                                bool _17823 = _17717 <= _17822;
                                                uint _17881;
                                                uint _17882;
                                                uint _17883;
                                                uint _17884;
                                                if (_17757 || (_17760 || _17823))
                                                {
                                                    _17881 = _17818;
                                                    _17882 = _17819;
                                                    _17883 = _17820;
                                                    _17884 = _17821;
                                                }
                                                else
                                                {
                                                    uint _20755;
                                                    uint _20756;
                                                    uint _20757;
                                                    uint _20758;
                                                    if (int(4294967295u) < int((_17822 | _17758) | _17743))
                                                    {
                                                        float _17830 = 0.5f - _17737;
                                                        float _17832 = 0.5f - _17742;
                                                        float _17833 = 0.5f - _17728;
                                                        float _17834 = _17830 + float(int(_17743));
                                                        float _17836 = _17832 + float(int(_17758));
                                                        float _17837 = _17834 * _17834;
                                                        bool _17838 = _17834 == 0.0f;
                                                        float _17840 = _17833 + float(int(_17822));
                                                        float _17843 = rsqrt(mad(_17840, _17840, mad(_17836, _17836, _17838 ? 0.0f : _17837)));
                                                        float _17844 = _17843 * _17834;
                                                        bool _17845 = _17843 == 0.0f;
                                                        float _17847 = (_17845 || _17838) ? 0.0f : _17844;
                                                        float _17848 = _17843 * _17836;
                                                        float _17852 = _17843 * _17840;
                                                        float _17856 = (-0.0f) - _479;
                                                        float _17857 = _17856 * _17847;
                                                        float _17862 = (-0.0f) - _468;
                                                        float _17864 = (-0.0f) - _484;
                                                        float _17866 = clamp(mad((_17845 || (_17840 == 0.0f)) ? 0.0f : _17852, _17864, mad(_17862, (_17845 || (_17836 == 0.0f)) ? 0.0f : _17848, ((_17856 == 0.0f) || (_17847 == 0.0f)) ? 0.0f : _17857)), 0.0f, 1.0f);
                                                        uint _17867 = asuint(_17866);
                                                        float _17868 = asfloat(_17821);
                                                        bool _17869 = _17866 > _17868;
                                                        _20755 = _17869 ? _17822 : _17818;
                                                        _20756 = _17869 ? _17743 : _17819;
                                                        _20757 = _17869 ? _17758 : _17820;
                                                        _20758 = asuint((((_17867 | _17821) & 2147483647u) == 0u) ? asfloat(_17867 & _17821) : max(_17866, _17868));
                                                    }
                                                    else
                                                    {
                                                        _20755 = _17818;
                                                        _20756 = _17819;
                                                        _20757 = _17820;
                                                        _20758 = _17821;
                                                    }
                                                    _17881 = _20755;
                                                    _17882 = _20756;
                                                    _17883 = _20757;
                                                    _17884 = _20758;
                                                }
                                                uint _17885 = 1u + _17743;
                                                bool _17887 = _17707 <= _17885;
                                                uint _17945;
                                                uint _17946;
                                                uint _17947;
                                                uint _17948;
                                                if (_17759 || (_17760 || _17887))
                                                {
                                                    _17945 = _17881;
                                                    _17946 = _17882;
                                                    _17947 = _17883;
                                                    _17948 = _17884;
                                                }
                                                else
                                                {
                                                    uint _20751;
                                                    uint _20752;
                                                    uint _20753;
                                                    uint _20754;
                                                    if (int(4294967295u) < int((_17731 | _17758) | _17885))
                                                    {
                                                        float _17894 = 0.5f - _17737;
                                                        float _17896 = 0.5f - _17742;
                                                        float _17897 = 0.5f - _17728;
                                                        float _17898 = _17894 + float(int(_17885));
                                                        float _17900 = _17896 + float(int(_17758));
                                                        float _17901 = _17898 * _17898;
                                                        bool _17902 = _17898 == 0.0f;
                                                        float _17904 = _17897 + float(int(_17731));
                                                        float _17907 = rsqrt(mad(_17904, _17904, mad(_17900, _17900, _17902 ? 0.0f : _17901)));
                                                        float _17908 = _17907 * _17898;
                                                        bool _17909 = _17907 == 0.0f;
                                                        float _17911 = (_17909 || _17902) ? 0.0f : _17908;
                                                        float _17912 = _17907 * _17900;
                                                        float _17916 = _17907 * _17904;
                                                        float _17920 = (-0.0f) - _479;
                                                        float _17921 = _17920 * _17911;
                                                        float _17926 = (-0.0f) - _468;
                                                        float _17928 = (-0.0f) - _484;
                                                        float _17930 = clamp(mad((_17909 || (_17904 == 0.0f)) ? 0.0f : _17916, _17928, mad(_17926, (_17909 || (_17900 == 0.0f)) ? 0.0f : _17912, ((_17920 == 0.0f) || (_17911 == 0.0f)) ? 0.0f : _17921)), 0.0f, 1.0f);
                                                        uint _17931 = asuint(_17930);
                                                        float _17932 = asfloat(_17884);
                                                        bool _17933 = _17930 > _17932;
                                                        _20751 = _17933 ? _17731 : _17881;
                                                        _20752 = _17933 ? _17885 : _17882;
                                                        _20753 = _17933 ? _17758 : _17883;
                                                        _20754 = asuint((((_17931 | _17884) & 2147483647u) == 0u) ? asfloat(_17931 & _17884) : max(_17930, _17932));
                                                    }
                                                    else
                                                    {
                                                        _20751 = _17881;
                                                        _20752 = _17882;
                                                        _20753 = _17883;
                                                        _20754 = _17884;
                                                    }
                                                    _17945 = _20751;
                                                    _17946 = _20752;
                                                    _17947 = _20753;
                                                    _17948 = _20754;
                                                }
                                                _17949 = (_17746 + 1u) + 1u;
                                                if (_17760 || (_17823 || _17887))
                                                {
                                                    _17749 = _17945;
                                                    _17751 = _17946;
                                                    _17753 = _17947;
                                                    _17755 = _17948;
                                                }
                                                else
                                                {
                                                    uint _20747;
                                                    uint _20748;
                                                    uint _20749;
                                                    uint _20750;
                                                    if (int(4294967295u) < int((_17822 | _17758) | _17885))
                                                    {
                                                        float _17956 = 0.5f - _17737;
                                                        float _17958 = 0.5f - _17742;
                                                        float _17959 = 0.5f - _17728;
                                                        float _17960 = _17956 + float(int(_17885));
                                                        float _17962 = _17958 + float(int(_17758));
                                                        float _17963 = _17960 * _17960;
                                                        bool _17964 = _17960 == 0.0f;
                                                        float _17966 = _17959 + float(int(_17822));
                                                        float _17969 = rsqrt(mad(_17966, _17966, mad(_17962, _17962, _17964 ? 0.0f : _17963)));
                                                        float _17970 = _17969 * _17960;
                                                        bool _17971 = _17969 == 0.0f;
                                                        float _17973 = (_17971 || _17964) ? 0.0f : _17970;
                                                        float _17974 = _17969 * _17962;
                                                        float _17978 = _17969 * _17966;
                                                        float _17982 = (-0.0f) - _479;
                                                        float _17983 = _17982 * _17973;
                                                        float _17988 = (-0.0f) - _468;
                                                        float _17990 = (-0.0f) - _484;
                                                        float _17992 = clamp(mad((_17971 || (_17966 == 0.0f)) ? 0.0f : _17978, _17990, mad(_17988, (_17971 || (_17962 == 0.0f)) ? 0.0f : _17974, ((_17982 == 0.0f) || (_17973 == 0.0f)) ? 0.0f : _17983)), 0.0f, 1.0f);
                                                        uint _17993 = asuint(_17992);
                                                        float _17994 = asfloat(_17948);
                                                        bool _17995 = _17992 > _17994;
                                                        _20747 = _17995 ? _17822 : _17945;
                                                        _20748 = _17995 ? _17885 : _17946;
                                                        _20749 = _17995 ? _17758 : _17947;
                                                        _20750 = asuint((((_17993 | _17948) & 2147483647u) == 0u) ? asfloat(_17993 & _17948) : max(_17992, _17994));
                                                    }
                                                    else
                                                    {
                                                        _20747 = _17945;
                                                        _20748 = _17946;
                                                        _20749 = _17947;
                                                        _20750 = _17948;
                                                    }
                                                    _17749 = _20747;
                                                    _17751 = _20748;
                                                    _17753 = _20749;
                                                    _17755 = _20750;
                                                }
                                                uint _17747 = (_17949 + 1u) + 1u;
                                                uint _17745 = _17744 + 1u;
                                                if ((_17747 == 8u) || (_17745 >= 4096u))
                                                {
                                                    break;
                                                }
                                                else
                                                {
                                                    _17744 = _17745;
                                                    _17746 = _17747;
                                                    _17748 = _17749;
                                                    _17750 = _17751;
                                                    _17752 = _17753;
                                                    _17754 = _17755;
                                                    continue;
                                                }
                                            }
                                            if (4294967295u != _17753)
                                            {
                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min((((_17749 + (((_17707 * uint(float(_17622))) * _17707) * _17717)) + (_17717 * _17751)) + ((_17717 * _17753) * _17707)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                            }
                                        }
                                        uint _18044 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                                        bool _18046 = (_18044 >> 31u) != 0u;
                                        uint _18050 = min((_18046 ? 606783u : _18044), 999999u);
                                        float _18058 = _17606 + _570;
                                        uint _18059 = asuint(_18058);
                                        uint _20589;
                                        uint _20599;
                                        uint _20609;
                                        uint _20619;
                                        uint _20629;
                                        uint _20639;
                                        uint _20649;
                                        uint _20659;
                                        uint _20669;
                                        uint _20679;
                                        uint _20689;
                                        uint _20699;
                                        uint _20709;
                                        uint _20719;
                                        uint _20729;
                                        uint _20739;
                                        bool _21685;
                                        if ((32.0f > _205) ? (!(asfloat(heap_ByteAddressBuffer(_18050).Load<uint>((min(((_18046 ? (_18044 << 4u) : 0u) + 160u), 2147483584u) >> 2u) * 4 + 0)) >= _18058)) : true)
                                        {
                                            _20589 = _206;
                                            _20599 = _11802;
                                            _20609 = _17544;
                                            _20619 = _11803;
                                            _20629 = _11804;
                                            _20639 = _11805;
                                            _20649 = _11806;
                                            _20659 = _11807;
                                            _20669 = _11808;
                                            _20679 = _18059;
                                            _20689 = _11810;
                                            _20699 = _11811;
                                            _20709 = _11813;
                                            _20719 = _17545;
                                            _20729 = _11812;
                                            _20739 = _14683;
                                            _21685 = _21683;
                                        }
                                        else
                                        {
                                            uint _18069 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                            uint _18070 = min(_18069, 999999u);
                                            uint _18079 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18069, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                            uint _18080 = 1200u + _18079;
                                            uint _18088 = 1204u + _18079;
                                            uint _18096 = 1208u + _18079;
                                            uint _18104 = 1212u + _18079;
                                            float _18111 = asfloat(heap_ByteAddressBuffer(_18070).Load<uint>((min(((_18104 < _18079) ? 1212u : _18104), 2147483584u) >> 2u) * 4 + 0));
                                            uint _18112 = 1292u + _18079;
                                            uint _18121 = asuint(mad(_18111, _17607, asfloat(heap_ByteAddressBuffer(_18070).Load<uint>((min(((_18080 < _18079) ? 1200u : _18080), 2147483584u) >> 2u) * 4 + 0))));
                                            uint _18125 = asuint(mad(_18111, _17608, asfloat(heap_ByteAddressBuffer(_18070).Load<uint>((min(((_18088 < _18079) ? 1204u : _18088), 2147483584u) >> 2u) * 4 + 0))));
                                            uint _18128;
                                            uint _18130;
                                            _18128 = 0u;
                                            _18130 = asuint(mad(asfloat(heap_ByteAddressBuffer(_18070).Load<uint>((min(((_18112 < _18079) ? 1292u : _18112), 2147483584u) >> 2u) * 4 + 0)), _17609, asfloat(heap_ByteAddressBuffer(_18070).Load<uint>((min(((_18096 < _18079) ? 1208u : _18096), 2147483584u) >> 2u) * 4 + 0))));
                                            bool _20399;
                                            bool _21684;
                                            uint _18126 = 0u;
                                            uint _18132 = _18125;
                                            uint _18134 = _18121;
                                            float _18136;
                                            float _18139;
                                            float _18142;
                                            uint _18147;
                                            bool _18150;
                                            for (;;)
                                            {
                                                _18136 = asfloat(_18134);
                                                bool _18138 = abs(_18136) > 1.0f;
                                                _18139 = asfloat(_18132);
                                                bool _18141 = abs(_18139) > 1.0f;
                                                _18142 = asfloat(_18130);
                                                bool _18144 = abs(_18142) > 1.0f;
                                                _18147 = (_18138 || (_18141 || _18144)) ? 4294967295u : 0u;
                                                _18150 = _18138 ? false : (_18141 ? false : (!_18144));
                                                uint _18178;
                                                if (_18150)
                                                {
                                                    _18178 = 0u;
                                                }
                                                else
                                                {
                                                    uint _18155 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                                    uint _18156 = min(_18155, 999999u);
                                                    uint _18165 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18155, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                    uint _18166 = 1836u + _18165;
                                                    _18178 = ((asuint(asfloat(heap_ByteAddressBuffer(_18156).Load<uint>((min(((_18166 < _18165) ? 1836u : _18166), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _18128) ? 4294967295u : 0u;
                                                }
                                                if (4294967295u == _18178)
                                                {
                                                    uint _18129 = _18128 + 1u;
                                                    uint _18539 = _18129 << 4u;
                                                    uint _18540 = _18539 + 1200u;
                                                    uint _18541 = _18539 + 1292u;
                                                    uint _18546 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                                    uint _18547 = min(_18546, 999999u);
                                                    uint _18556 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18546, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                    uint _18557 = _18540 + _18556;
                                                    uint _18565 = _18540 + 4u;
                                                    uint _18566 = _18565 + _18556;
                                                    uint _18574 = _18540 + 8u;
                                                    uint _18575 = _18574 + _18556;
                                                    uint _18583 = _18540 + 12u;
                                                    uint _18584 = _18583 + _18556;
                                                    float _18591 = asfloat(heap_ByteAddressBuffer(_18547).Load<uint>((min(((_18584 < _18556) ? _18583 : _18584), 2147483584u) >> 2u) * 4 + 0));
                                                    uint _18592 = _18541 + _18556;
                                                    uint _18127 = _18126 + 1u;
                                                    if (_18127 < 4096u)
                                                    {
                                                        _18126 = _18127;
                                                        _18128 = _18129;
                                                        _18130 = asuint(mad(asfloat(heap_ByteAddressBuffer(_18547).Load<uint>((min(((_18592 < _18556) ? _18541 : _18592), 2147483584u) >> 2u) * 4 + 0)), _17609, asfloat(heap_ByteAddressBuffer(_18547).Load<uint>((min(((_18575 < _18556) ? _18574 : _18575), 2147483584u) >> 2u) * 4 + 0))));
                                                        _18132 = asuint(mad(_18591, _17608, asfloat(heap_ByteAddressBuffer(_18547).Load<uint>((min(((_18566 < _18556) ? _18565 : _18566), 2147483584u) >> 2u) * 4 + 0))));
                                                        _18134 = asuint(mad(_18591, _17607, asfloat(heap_ByteAddressBuffer(_18547).Load<uint>((min(((_18557 < _18556) ? _18540 : _18557), 2147483584u) >> 2u) * 4 + 0))));
                                                        continue;
                                                    }
                                                    else
                                                    {
                                                        _21684 = true;
                                                        _20399 = false;
                                                        break;
                                                    }
                                                }
                                                else
                                                {
                                                    _21684 = false;
                                                    _20399 = true;
                                                    break;
                                                }
                                            }
                                            uint _20588;
                                            uint _20598;
                                            uint _20608;
                                            uint _20618;
                                            uint _20628;
                                            uint _20638;
                                            uint _20648;
                                            uint _20658;
                                            uint _20668;
                                            uint _20678;
                                            uint _20688;
                                            uint _20698;
                                            uint _20708;
                                            uint _20718;
                                            uint _20728;
                                            uint _20738;
                                            if (_20399)
                                            {
                                                uint _20587;
                                                uint _20597;
                                                uint _20607;
                                                uint _20617;
                                                uint _20627;
                                                uint _20637;
                                                uint _20647;
                                                uint _20657;
                                                uint _20667;
                                                uint _20677;
                                                uint _20687;
                                                uint _20697;
                                                uint _20707;
                                                uint _20717;
                                                uint _20727;
                                                uint _20737;
                                                if (4294967295u == _18147)
                                                {
                                                    _20587 = _18130;
                                                    _20597 = _11802;
                                                    _20607 = _17544;
                                                    _20617 = _11803;
                                                    _20627 = _11804;
                                                    _20637 = _11805;
                                                    _20647 = _11806;
                                                    _20657 = _11807;
                                                    _20667 = _11808;
                                                    _20677 = _18059;
                                                    _20687 = _11810;
                                                    _20697 = _11811;
                                                    _20707 = _11813;
                                                    _20717 = _17545;
                                                    _20727 = _11812;
                                                    _20737 = _14683;
                                                }
                                                else
                                                {
                                                    uint _18185 = asuint(asfloat(table_lists.Load<uint>((_643 >> 2u) * 4 + 0)));
                                                    uint _18186 = min(_18185, 999999u);
                                                    uint _18195 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18185, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                    uint _18196 = 1032u + _18195;
                                                    uint _18204 = asuint(asfloat(heap_ByteAddressBuffer(_18186).Load<uint>((min(((_18196 < _18195) ? 1032u : _18196), 2147483584u) >> 2u) * 4 + 0)));
                                                    uint _18205 = 1036u + _18195;
                                                    uint _18214 = asuint(asfloat(heap_ByteAddressBuffer(_18186).Load<uint>((min(((_18205 < _18195) ? 1036u : _18205), 2147483584u) >> 2u) * 4 + 0)));
                                                    uint _18220 = min((((_113 + 3776u) >> 5u) << 2u), 2147483584u);
                                                    uint _18225 = asuint(asfloat(table_lists.Load<uint>((_948 >> 2u) * 4 + 0)));
                                                    bool _18227 = (_18225 >> 31u) != 0u;
                                                    uint _18231 = min((_18227 ? 606783u : _18225), 999999u);
                                                    float2 _18240 = asfloat(uint2(_595, heap_ByteAddressBuffer(_18231).Load<uint>(((min(((_18227 ? (_18225 << 4u) : 0u) + 112u), 2147483584u) >> 2u) + 1u) * 4 + 0)));
                                                    float _18241 = _18240.y;
                                                    float _18242 = mad(_18142, 0.5f, 0.5f);
                                                    float _18243 = mad(_18139, 0.5f, 0.5f);
                                                    uint _18244 = uint(float(_18128));
                                                    float _18245 = float(_18214);
                                                    float _18246 = float(_18204);
                                                    float _18248 = _18245 * _18242;
                                                    float _18252 = ((_18245 == 0.0f) || (_18242 == 0.0f)) ? 0.0f : _18248;
                                                    float _18254 = _18246 * _18243;
                                                    bool _18255 = _18246 == 0.0f;
                                                    float _18258 = (_18255 || (_18243 == 0.0f)) ? 0.0f : _18254;
                                                    float _18259 = mad(_18136, 0.5f, 0.5f);
                                                    uint _18260 = uint(int(mad(_18245, _18242, -0.5f)));
                                                    uint _18261 = uint(int(mad(_18246, _18243, -0.5f)));
                                                    float _18263 = _18246 * _18259;
                                                    float _18266 = (_18255 || (_18259 == 0.0f)) ? 0.0f : _18263;
                                                    uint _18267 = uint(int(mad(_18246, _18259, -0.5f)));
                                                    uint _18471;
                                                    uint _18268 = 0u;
                                                    uint _18270 = 0u;
                                                    bool _18273;
                                                    uint _18274;
                                                    bool _18275;
                                                    bool _18276;
                                                    bool _18278;
                                                    for (;;)
                                                    {
                                                        _18273 = _18204 <= _18261;
                                                        _18274 = (_18270 >> 2u) + _18267;
                                                        _18275 = _18214 <= _18260;
                                                        _18276 = _18204 <= _18274;
                                                        _18278 = _18273 || (_18275 || _18276);
                                                        if (!_18278)
                                                        {
                                                            if (int(4294967295u) < int((_18260 | _18274) | _18261))
                                                            {
                                                                float _18283 = 0.5f - _18258;
                                                                float _18285 = 0.5f - _18266;
                                                                float _18286 = _18283 + float(int(_18261));
                                                                float _18288 = _18285 + float(int(_18274));
                                                                float _18289 = 0.5f - _18252;
                                                                float _18290 = _18286 * _18286;
                                                                bool _18291 = _18286 == 0.0f;
                                                                float _18293 = _18289 + float(int(_18260));
                                                                float _18296 = rsqrt(mad(_18293, _18293, mad(_18288, _18288, _18291 ? 0.0f : _18290)));
                                                                float _18297 = _18296 * _18286;
                                                                bool _18298 = _18296 == 0.0f;
                                                                float _18300 = (_18298 || _18291) ? 0.0f : _18297;
                                                                float _18301 = _18296 * _18288;
                                                                float _18305 = (-0.0f) - _479;
                                                                float _18306 = _18305 * _18300;
                                                                float _18311 = _18296 * _18293;
                                                                float _18315 = (-0.0f) - _468;
                                                                float _18317 = (-0.0f) - _484;
                                                                if (0.0f < clamp(mad((_18298 || (_18293 == 0.0f)) ? 0.0f : _18311, _18317, mad(_18315, (_18298 || (_18288 == 0.0f)) ? 0.0f : _18301, ((_18305 == 0.0f) || (_18300 == 0.0f)) ? 0.0f : _18306)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_18220 >> 2u) * 4 + 0))), 999999u))[min((((_18260 + (((_18204 * _18244) * _18204) * _18214)) + (_18214 * _18261)) + ((_18214 * _18274) * _18204)), 134217727u)] = _18241.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _18340 = 1u + _18260;
                                                        bool _18341 = _18214 <= _18340;
                                                        if (!(_18273 || (_18276 || _18341)))
                                                        {
                                                            if (int(4294967295u) < int((_18340 | _18274) | _18261))
                                                            {
                                                                float _18348 = 0.5f - _18258;
                                                                float _18350 = 0.5f - _18266;
                                                                float _18351 = _18348 + float(int(_18261));
                                                                float _18353 = _18350 + float(int(_18274));
                                                                float _18354 = 0.5f - _18252;
                                                                float _18355 = _18351 * _18351;
                                                                bool _18356 = _18351 == 0.0f;
                                                                float _18358 = _18354 + float(int(_18340));
                                                                float _18361 = rsqrt(mad(_18358, _18358, mad(_18353, _18353, _18356 ? 0.0f : _18355)));
                                                                float _18362 = _18361 * _18351;
                                                                bool _18363 = _18361 == 0.0f;
                                                                float _18365 = (_18363 || _18356) ? 0.0f : _18362;
                                                                float _18366 = _18361 * _18353;
                                                                float _18370 = _18361 * _18358;
                                                                float _18374 = (-0.0f) - _479;
                                                                float _18375 = _18374 * _18365;
                                                                float _18380 = (-0.0f) - _468;
                                                                float _18382 = (-0.0f) - _484;
                                                                if (0.0f < clamp(mad((_18363 || (_18358 == 0.0f)) ? 0.0f : _18370, _18382, mad(_18380, (_18363 || (_18353 == 0.0f)) ? 0.0f : _18366, ((_18374 == 0.0f) || (_18365 == 0.0f)) ? 0.0f : _18375)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_18220 >> 2u) * 4 + 0))), 999999u))[min((((_18340 + (((_18204 * _18244) * _18204) * _18214)) + (_18214 * _18261)) + ((_18214 * _18274) * _18204)), 134217727u)] = _18241.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _18405 = 1u + _18261;
                                                        bool _18407 = _18204 <= _18405;
                                                        if (!(_18275 || (_18276 || _18407)))
                                                        {
                                                            if (int(4294967295u) < int((_18260 | _18274) | _18405))
                                                            {
                                                                float _18414 = 0.5f - _18258;
                                                                float _18416 = 0.5f - _18266;
                                                                float _18417 = _18414 + float(int(_18405));
                                                                float _18419 = _18416 + float(int(_18274));
                                                                float _18420 = 0.5f - _18252;
                                                                float _18421 = _18417 * _18417;
                                                                bool _18422 = _18417 == 0.0f;
                                                                float _18424 = _18420 + float(int(_18260));
                                                                float _18427 = rsqrt(mad(_18424, _18424, mad(_18419, _18419, _18422 ? 0.0f : _18421)));
                                                                float _18428 = _18427 * _18417;
                                                                bool _18429 = _18427 == 0.0f;
                                                                float _18431 = (_18429 || _18422) ? 0.0f : _18428;
                                                                float _18432 = _18427 * _18419;
                                                                float _18436 = _18427 * _18424;
                                                                float _18440 = (-0.0f) - _479;
                                                                float _18441 = _18440 * _18431;
                                                                float _18446 = (-0.0f) - _468;
                                                                float _18448 = (-0.0f) - _484;
                                                                if (0.0f < clamp(mad((_18429 || (_18424 == 0.0f)) ? 0.0f : _18436, _18448, mad(_18446, (_18429 || (_18419 == 0.0f)) ? 0.0f : _18432, ((_18440 == 0.0f) || (_18431 == 0.0f)) ? 0.0f : _18441)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_18220 >> 2u) * 4 + 0))), 999999u))[min((((_18260 + (((_18204 * _18244) * _18204) * _18214)) + (_18214 * _18405)) + ((_18214 * _18274) * _18204)), 134217727u)] = _18241.xxxx;
                                                                }
                                                            }
                                                        }
                                                        _18471 = (_18270 + 1u) + 1u;
                                                        if (!(_18276 || (_18341 || _18407)))
                                                        {
                                                            if (int(4294967295u) < int((_18340 | _18274) | _18405))
                                                            {
                                                                float _18478 = 0.5f - _18258;
                                                                float _18480 = 0.5f - _18266;
                                                                float _18481 = _18478 + float(int(_18405));
                                                                float _18483 = _18480 + float(int(_18274));
                                                                float _18484 = 0.5f - _18252;
                                                                float _18485 = _18481 * _18481;
                                                                bool _18486 = _18481 == 0.0f;
                                                                float _18488 = _18484 + float(int(_18340));
                                                                float _18491 = rsqrt(mad(_18488, _18488, mad(_18483, _18483, _18486 ? 0.0f : _18485)));
                                                                float _18492 = _18491 * _18481;
                                                                bool _18493 = _18491 == 0.0f;
                                                                float _18495 = (_18493 || _18486) ? 0.0f : _18492;
                                                                float _18496 = _18491 * _18483;
                                                                float _18500 = _18491 * _18488;
                                                                float _18504 = (-0.0f) - _479;
                                                                float _18505 = _18504 * _18495;
                                                                float _18510 = (-0.0f) - _468;
                                                                float _18512 = (-0.0f) - _484;
                                                                if (0.0f < clamp(mad((_18493 || (_18488 == 0.0f)) ? 0.0f : _18500, _18512, mad(_18510, (_18493 || (_18483 == 0.0f)) ? 0.0f : _18496, ((_18504 == 0.0f) || (_18495 == 0.0f)) ? 0.0f : _18505)), 0.0f, 1.0f))
                                                                {
                                                                    heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_18220 >> 2u) * 4 + 0))), 999999u))[min((((_18340 + (((_18204 * _18244) * _18204) * _18214)) + (_18214 * _18405)) + ((_18214 * _18274) * _18204)), 134217727u)] = _18241.xxxx;
                                                                }
                                                            }
                                                        }
                                                        uint _18271 = (_18471 + 1u) + 1u;
                                                        uint _18269 = _18268 + 1u;
                                                        if ((_18271 == 8u) || (_18269 >= 4096u))
                                                        {
                                                            break;
                                                        }
                                                        else
                                                        {
                                                            _18268 = _18269;
                                                            _18270 = _18271;
                                                            continue;
                                                        }
                                                    }
                                                    _20587 = _18260;
                                                    _20597 = _11802;
                                                    _20607 = _17544;
                                                    _20617 = _11803;
                                                    _20627 = _11804;
                                                    _20637 = _11805;
                                                    _20647 = _11806;
                                                    _20657 = _11807;
                                                    _20667 = _11808;
                                                    _20677 = _18059;
                                                    _20687 = _11810;
                                                    _20697 = _11811;
                                                    _20707 = _11813;
                                                    _20717 = _17545;
                                                    _20727 = _11812;
                                                    _20737 = _14683;
                                                }
                                                _20588 = _20587;
                                                _20598 = _20597;
                                                _20608 = _20607;
                                                _20618 = _20617;
                                                _20628 = _20627;
                                                _20638 = _20637;
                                                _20648 = _20647;
                                                _20658 = _20657;
                                                _20668 = _20667;
                                                _20678 = _20677;
                                                _20688 = _20687;
                                                _20698 = _20697;
                                                _20708 = _20707;
                                                _20718 = _20717;
                                                _20728 = _20727;
                                                _20738 = _20737;
                                            }
                                            else
                                            {
                                                _20588 = _595;
                                                _20598 = _595;
                                                _20608 = _595;
                                                _20618 = _595;
                                                _20628 = _595;
                                                _20638 = _595;
                                                _20648 = _595;
                                                _20658 = _595;
                                                _20668 = _595;
                                                _20678 = _595;
                                                _20688 = _595;
                                                _20698 = _595;
                                                _20708 = _595;
                                                _20718 = _595;
                                                _20728 = _595;
                                                _20738 = _595;
                                            }
                                            _20589 = _20588;
                                            _20599 = _20598;
                                            _20609 = _20608;
                                            _20619 = _20618;
                                            _20629 = _20628;
                                            _20639 = _20638;
                                            _20649 = _20648;
                                            _20659 = _20658;
                                            _20669 = _20668;
                                            _20679 = _20678;
                                            _20689 = _20688;
                                            _20699 = _20698;
                                            _20709 = _20708;
                                            _20719 = _20718;
                                            _20729 = _20728;
                                            _20739 = _20738;
                                            _21685 = _21684;
                                        }
                                        _20590 = _20589;
                                        _20600 = _20599;
                                        _20610 = _20609;
                                        _20620 = _20619;
                                        _20630 = _20629;
                                        _20640 = _20639;
                                        _20650 = _20649;
                                        _20660 = _20659;
                                        _20670 = _20669;
                                        _20680 = _20679;
                                        _20690 = _20689;
                                        _20700 = _20699;
                                        _20710 = _20709;
                                        _20720 = _20719;
                                        _20730 = _20729;
                                        _20740 = _20739;
                                        _21686 = _21685;
                                    }
                                    else
                                    {
                                        _20590 = _595;
                                        _20600 = _595;
                                        _20610 = _595;
                                        _20620 = _595;
                                        _20630 = _595;
                                        _20640 = _595;
                                        _20650 = _595;
                                        _20660 = _595;
                                        _20670 = _595;
                                        _20680 = _595;
                                        _20690 = _595;
                                        _20700 = _595;
                                        _20710 = _595;
                                        _20720 = _595;
                                        _20730 = _595;
                                        _20740 = _595;
                                        _21686 = _21683;
                                    }
                                    _20591 = _20590;
                                    _20601 = _20600;
                                    _20611 = _20610;
                                    _20621 = _20620;
                                    _20631 = _20630;
                                    _20641 = _20640;
                                    _20651 = _20650;
                                    _20661 = _20660;
                                    _20671 = _20670;
                                    _20681 = _20680;
                                    _20691 = _20690;
                                    _20701 = _20700;
                                    _20711 = _20710;
                                    _20721 = _20720;
                                    _20731 = _20730;
                                    _20741 = _20740;
                                    _21687 = _21686;
                                }
                                else
                                {
                                    _20591 = _206;
                                    _20601 = _11802;
                                    _20611 = _17544;
                                    _20621 = _11803;
                                    _20631 = _11804;
                                    _20641 = _11805;
                                    _20651 = _11806;
                                    _20661 = _11807;
                                    _20671 = _11808;
                                    _20681 = _11809;
                                    _20691 = _11810;
                                    _20701 = _11811;
                                    _20711 = _11813;
                                    _20721 = _17545;
                                    _20731 = 0u;
                                    _20741 = _14683;
                                    _21687 = _21682;
                                }
                                _20592 = _20591;
                                _20602 = _20601;
                                _20612 = _20611;
                                _20622 = _20621;
                                _20632 = _20631;
                                _20642 = _20641;
                                _20652 = _20651;
                                _20662 = _20661;
                                _20672 = _20671;
                                _20682 = _20681;
                                _20692 = _20691;
                                _20702 = _20701;
                                _20712 = _20711;
                                _20722 = _20721;
                                _20732 = _20731;
                                _20742 = _20741;
                                _21688 = _21687;
                            }
                            else
                            {
                                _20592 = _595;
                                _20602 = _595;
                                _20612 = _595;
                                _20622 = _595;
                                _20632 = _595;
                                _20642 = _595;
                                _20652 = _595;
                                _20662 = _595;
                                _20672 = _595;
                                _20682 = _595;
                                _20692 = _595;
                                _20702 = _595;
                                _20712 = _595;
                                _20722 = _595;
                                _20732 = _595;
                                _20742 = _595;
                                _21688 = _21682;
                            }
                            _20593 = _20592;
                            _20603 = _20602;
                            _20613 = _20612;
                            _20623 = _20622;
                            _20633 = _20632;
                            _20643 = _20642;
                            _20653 = _20652;
                            _20663 = _20662;
                            _20673 = _20672;
                            _20683 = _20682;
                            _20693 = _20692;
                            _20703 = _20702;
                            _20713 = _20712;
                            _20723 = _20722;
                            _20733 = _20732;
                            _20743 = _20742;
                            _21689 = _21688;
                        }
                        else
                        {
                            _20593 = _595;
                            _20603 = _595;
                            _20613 = _595;
                            _20623 = _595;
                            _20633 = _595;
                            _20643 = _595;
                            _20653 = _595;
                            _20663 = _595;
                            _20673 = _595;
                            _20683 = _595;
                            _20693 = _595;
                            _20703 = _595;
                            _20713 = _595;
                            _20723 = _595;
                            _20733 = _595;
                            _20743 = _595;
                            _21689 = _21677;
                        }
                        _20594 = _20593;
                        _20604 = _20603;
                        _20614 = _20613;
                        _20624 = _20623;
                        _20634 = _20633;
                        _20644 = _20643;
                        _20654 = _20653;
                        _20664 = _20663;
                        _20674 = _20673;
                        _20684 = _20683;
                        _20694 = _20693;
                        _20704 = _20703;
                        _20714 = _20713;
                        _20724 = _20723;
                        _20734 = _20733;
                        _20744 = _20743;
                        _21690 = _21689;
                    }
                    else
                    {
                        _20594 = _595;
                        _20604 = _595;
                        _20614 = _595;
                        _20624 = _595;
                        _20634 = _595;
                        _20644 = _595;
                        _20654 = _595;
                        _20664 = _595;
                        _20674 = _595;
                        _20684 = _595;
                        _20694 = _595;
                        _20704 = _595;
                        _20714 = _595;
                        _20724 = _595;
                        _20734 = _595;
                        _20744 = _595;
                        _21690 = _21672;
                    }
                    _20595 = _20594;
                    _20605 = _20604;
                    _20615 = _20614;
                    _20625 = _20624;
                    _20635 = _20634;
                    _20645 = _20644;
                    _20655 = _20654;
                    _20665 = _20664;
                    _20675 = _20674;
                    _20685 = _20684;
                    _20695 = _20694;
                    _20705 = _20704;
                    _20715 = _20714;
                    _20725 = _20724;
                    _20735 = _20734;
                    _20745 = _20744;
                    _21691 = _21690;
                }
                else
                {
                    _20595 = _595;
                    _20605 = _595;
                    _20615 = _595;
                    _20625 = _595;
                    _20635 = _595;
                    _20645 = _595;
                    _20655 = _595;
                    _20665 = _595;
                    _20675 = _595;
                    _20685 = _595;
                    _20695 = _595;
                    _20705 = _595;
                    _20715 = _595;
                    _20725 = _595;
                    _20735 = _595;
                    _20745 = _595;
                    _21691 = _21658;
                }
                _20596 = _20595;
                _20606 = _20605;
                _20616 = _20615;
                _20626 = _20625;
                _20636 = _20635;
                _20646 = _20645;
                _20656 = _20655;
                _20666 = _20665;
                _20676 = _20675;
                _20686 = _20685;
                _20696 = _20695;
                _20706 = _20705;
                _20716 = _20715;
                _20726 = _20725;
                _20736 = _20735;
                _20746 = _20745;
                _20326 = _21691;
            }
            else
            {
                _20596 = _595;
                _20606 = _595;
                _20616 = _595;
                _20626 = _595;
                _20636 = _595;
                _20646 = _595;
                _20656 = _595;
                _20666 = _595;
                _20676 = _595;
                _20686 = _595;
                _20696 = _595;
                _20706 = _595;
                _20716 = _595;
                _20726 = _595;
                _20736 = _595;
                _20746 = _595;
                _20326 = _21650;
            }
            if (_20326)
            {
                return;
            }
            _18735 = _20596;
            _18736 = _20606;
            _18737 = _20616;
            _18738 = _20626;
            _18739 = _20636;
            _18740 = _20646;
            _18741 = _20656;
            _18742 = _20666;
            _18743 = _20676;
            _18744 = _20686;
            _18745 = _20696;
            _18746 = _20706;
            _18747 = _20716;
            _18748 = _20726;
            _18749 = _20736;
            _18750 = _20746;
        }
        float _18753 = asfloat(_18746);
        float _18754 = 2047.0f * _18753;
        uint _18761 = _18744 & 2147483647u;
        uint _18762 = _18761 - 939524096u;
        uint _18768 = ((_18762 + 4095u) + ((_18762 >> 13u) & 1u)) >> 13u;
        uint _18774 = _18761 >> 23u;
        uint _18775 = 126u - _18774;
        uint _18778 = (_18775 > 31u) ? 31u : _18775;
        uint _18783 = (_18774 == 0u) ? 0u : ((_18761 & 8388607u) | 8388608u);
        uint _18784 = _18783 >> _18778;
        uint _18785 = _18778 - 1u;
        float _18811 = asfloat(_18741);
        float _18812 = 2047.0f * _18811;
        uint _18837 = min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
        uint _18875 = (_184 << 1u) + _184;
        heap_RWBuffer_float4(_18837)[min(_18875, 134217727u)] = asfloat((((_18736 << 27u) | ((0u != _18750) ? 32768u : 0u)) | (uint((_18811 == 0.0f) ? 0.0f : _18812) << 16u)) | (32767u & ((_18735 & 4294901760u) | ((((_18761 > 2139095040u) ? (((_18761 >> 13u) & 1023u) | 32256u) : ((_18761 < 947912704u) ? (_18784 + (((_18783 >> _18785) & 1u) & (uint((_18783 & ((1u << _18785) - 1u)) != 0u) | (_18784 & 1u)))) : ((_18761 == 2139095040u) ? 31744u : ((_18768 >= 31744u) ? 31744u : _18768)))) | ((_18744 >> 16u) & 32768u)) & 65535u)))).xxxx;
        heap_RWBuffer_float4(_18837)[min((1u + _18875), 134217727u)] = asfloat(((130048u & (_18747 << 10u)) | (_18740 << 17u)) | (1023u & _18739)).xxxx;
        heap_RWBuffer_float4(_18837)[min((2u + _18875), 134217727u)] = asfloat(((((((0u != _18748) ? 268435456u : 0u) | ((0u != _18745) ? 1073741824u : 0u)) | ((0u != _18749) ? 2147483648u : 0u)) | uint((_18753 == 0.0f) ? 0.0f : _18754)) | (268433408u & (_18743 << 11u))) | ((0u != _18742) ? 536870912u : 0u)).xxxx;
        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 384u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[_209] = asfloat(_18738).xxxx;
        _18893 = _18737;
    }
    else
    {
        _18893 = 65535u;
    }
    bool _18894 = 65535u != _18893;
    if (_18894)
    {
        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(((_146 << 7u) + _145), 134217727u)] = asfloat(_18893).xxxx;
    }
    uint _18916 = min((((_81 + 256u) >> 5u) << 2u), 2147483584u);
    uint _18920;
    uint _18917 = 0u;
    uint _18919 = 1u;
    bool _18921;
    for (;;)
    {
        _18921 = 0u != _18919;
        if (_18921)
        {
            uint _18922 = WaveReadLaneFirst(_18893);
            bool _18923 = _18922 == _18893;
            if (!(_18894 ? (!_18923) : true))
            {
                bool _18926 = _18894 && _18923;
                uint _18928 = WaveActiveSum(uint(_18926));
                if (firstbitlow(WaveActiveBallot(_18926).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))
                {
                    uint _18940 = _18922 * 4u;
                    uint _18945 = asuint(asfloat(table_lists.Load<uint>((_18916 >> 2u) * 4 + 0)));
                    uint _18953 = asuint(asfloat(view_shifts.Load<uint>((min((min(_18945, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _18954 = _18940 + _18953;
                    uint _18962;
                    heap_RWByteAddressBuffer(min(_18945, 999999u)).InterlockedAdd((min(((_18954 < _18953) ? _18940 : _18954), 2147483584u) >> 2u) * 4 + 0, _18928, _18962);
                }
            }
            _18920 = 1u ^ uint(_18923);
        }
        else
        {
            _18920 = 0u;
        }
        uint _18918 = _18917 + 1u;
        if ((countbits(WaveActiveBallot(0u != _18920).x) != 0u) && (_18918 < 4096u))
        {
            _18917 = _18918;
            _18919 = _18920;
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
