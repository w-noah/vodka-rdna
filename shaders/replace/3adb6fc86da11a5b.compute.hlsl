// 3adb6fc86da11a5b, compute: ScreenProbes_TraceRays_RayBinning_BVH_Shared_ShaderBinning.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program with its walks left in, turned into HLSL
// (dxil-spirv, then SPIRV-Cross) with its bindings restored as the
// translation makes them (README "Bindings"): heap views through ResourceDescriptorHeap at the slots the
// translation reads from the table lists (t252 space1), this host's view heap clamps (null slot 999999), user
// data b0 space0, [WaveSize(32)] [numthreads(32, 1, 1)]. Every name is a number of the decompile. The program is
// the 32-bit form of 9ac4b1d124bf5473 (the top level walked by the whole wave, the instance pointer in a scalar).
//
// The changes, each a console walk from its entry E to its exit X made one host query (marked `// site N` at
// its TraceRayInline):
// - Structure views (3adb6fc86da11a5b.compute.views): view 0, T5 +0x60, table at root parameter 1 dword 24 ->
//   scene0 at t248 space1 (site 1); view 1, T5 +0xc0, root parameter 1 dword 48 -> scene1 at t249 space1
//   (sites 2, 3). Each view's address words are user dwords Other(257)/(258) of that root parameter and dword in
//   the translation; after the change the code reads them nowhere.
// - The root loads (header +48 at 0x7fc, 0x1acc, 0x283c), which skip a walk on an empty structure, are the
//   constants that take the walk: a host query decides an empty structure itself.
// - The walks' memory reads (memory_copy_* on memory_pages t254, fault notes to memory_faults u253) and the
//   walks' LDS stack (groupshared _50) go with the walks: t254, u253 and _50 are not declared, and no
//   memory_copy_* call is left. The program reads no title memory by address.
// - Each query is traced only on lanes whose ray is not NaN and whose t max is >= 0; other lanes take the query's
//   miss values.
// - The stop. Each console walk counts its passes in a register of the lane (v17 / v34 / v35 at sites 1 / 2 / 3,
//   0 at E, one more per pass of the top-level and of the bottom-level loop: 0x8c0, 0xfdc / 0x1b60, 0x226c /
//   0x28d0, 0x2fdc) and leaves where the count has reached the cap s50 (`v_cmp_le_u32 s50, count` at 0x16cc /
//   0x2644 / 0x33b4). s50 is T5 +0x1c0 byte 0x78 (`s_buffer_load_dword` at 0x5f4; _954 here), which the title
//   sets to 0xFFFF. Each Proceed loop counts the candidates it is entered for from 0 and, before a candidate's
//   body, ends the query (Abort) and leaves where _954 <= the count. The code after X gets the loop's count, which
//   its cap test (s50 <= count at 0x1814 / 0x2724 / 0x3494, the translation's) reads, so a capped lane takes the
//   console's capped paths, and the query's committed hit as it stands. A pass of the console's walk is a node
//   visit and a pass of the loop a candidate, and a ray has no more candidates than node visits: the host's stop
//   never ends a ray the console's would not have ended, and may let one go on that the console's would have
//   ended.
// - Site 1 (E 0x8b0, X 0x17c8): scene0, RAY_FLAG_CULL_BACK_FACING_TRIANGLES (cull multiplier 1 at 0xf38; the
//   opaque test at 0x1284 / 0x12a0 stays the instance's and triangle's, so no FORCE flag), mask 0xda (instance
//   +48 & 0xda000000 at 0xafc), t min 0 (`v_cmp_le_f32 0, v52` at 0x1224), t max v27 (T5 ray t or 10000.0),
//   origin P + 1e-4 dir (v21-v23), direction v7-v9.
//   The candidate body (C 0x12a8 to J 0x1594, the record-driven decision of the table bin's word: bits 0x1000,
//   0x800, 0x3c000 and 9) stands inside the Proceed loop with its accumulators v15 / v24 (bit 9: nearest t,
//   instance +48 & 1023), v26 (0x1000: least t), v31 / v32 (0x800: instance +48 & 1023 + 1, nearest t), v35 /
//   v36 (0x3c000: nearest t, the packed word with the primitive), their entry values those set before E
//   (0x7b0-0x878). Where the console reads the wave's top-level instance (s62, s[30:31]) each lane reads its own
//   candidate's: instance +52 -> CandidateInstanceContributionToHitGroupIndex, +48 -> CandidateInstanceID,
//   +60 the base 0 with triangle +48 >> 8 -> CandidateGeometryIndex, triangle +52 / +56 by kind ->
//   CandidatePrimitiveIndex; t v52 -> CandidateTriangleRayT. J's v59 == -1 commits (CommitNonOpaqueTriangleHit).
//   At X: v33 / v34 (triangle, instance) 1 on a hit, 0 on a miss; v27 the committed t, else t max; v28 hit kind
//   0xFE front / 0xFF back, else 0; v29 / v30 the barycentrics, else 0; v17 the loop's count; the accumulators as
//   the loop leaves them. _4519, the lane's
//   mbcnt the translation carries through the walk, keeps its value at E; nothing after X reads it.
//   After X, the loads through v34 / v33: +52 (0x1888) -> CommittedInstanceContributionToHitGroupIndex; +60 base 0
//   with triangle +48 (0x18b4 / 0x18e8, 0x1930 / 0x1964) -> CommittedGeometryIndex; +112 (0x19b4) ->
//   CommittedInstanceIndex; +60 base 0 with triangle +52 / +56 (0x19e4 / 0x1a24) -> CommittedPrimitiveIndex; each
//   0 on a miss.
// - Site 2 (E 0x1b50, X 0x2720) and site 3 (E 0x28c0, X 0x3490): scene1, RAY_FLAG_FORCE_NON_OPAQUE (cull
//   multiplier 0 at 0x21d0 / 0x2f40; force field the constant 8 at 0x21d8 / 0x2f48, the opaque test never 1),
//   mask 0xff (instance +48 > 0xffffff at 0x1d9c / 0x2b0c), t min 0 (0x24b4 / 0x3224), t max 10000.0, origin P
//   (v10 v12 v13), direction v7-v9. The body (0x2508-0x2538 / 0x3278-0x32a8): a front face (hit kind 0xFE, from
//   the denominator's sign and the instance's winding: CandidateTriangleFrontFace) keeps the least t in v27 / v29
//   (the translation's minimum with its signed-zero form), a back face commits. At X: v32 / v36 the back-face
//   triangle 1 on a hit, 0 on a miss; v26 / v28 the committed t, else 10000.0; v34 / v35 the loop's count; v27 / v29.
//   Site 2's walk also overwrote v35 / v37 (_7762, _7763), which nothing after X2 reads; they keep their entry
//   values.
//
// Not established:
// - The accumulators of site 1 and the front-face minimum of sites 2-3 depend on which candidates are seen before
//   the walk's committed t shrinks past them: the host's traversal order is not the console's, so a candidate the
//   console never reached may count on the host and the reverse, as for 9ac4b1d124bf5473.
// - What the table bin's bits (0x1000, 0x800, 0x3c000, 9) and the outputs mean to the code after X.
// - Which scene the two views are: the views file places them; what the title builds there is not read here.

static uint _592;
static bool _13229;

ByteAddressBuffer table_lists : register(t252, space1);
ByteAddressBuffer view_shifts : register(t253, space1);
cbuffer _44_46 : register(b0, space0)
{
    float4 _46_m0[4] : packoffset(c0);
};


// The host top level of structure view 0 (3adb6fc86da11a5b.compute.views: table at root parameter 1, dword 24; site 1).
RaytracingAccelerationStructure scene0 : register(t248, space1);
// The host top level of structure view 1 (table at root parameter 1, dword 48; sites 2, 3).
RaytracingAccelerationStructure scene1 : register(t249, space1);
// The queries of sites 1, 2 and 3.
static RayQuery<RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q1;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q2;
static RayQuery<RAY_FLAG_FORCE_NON_OPAQUE | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> _q3;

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
    uint _116 = _63.w;
    uint4 _119 = asuint(_46_m0[3u]);
    uint _120 = _119.x;
    uint _121 = _119.y;
    uint _143;
    uint _144;
    if (((_106 >> 27u) + 4294967295u) >= _75)
    {
        uint _138 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min(((_81 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(min(((_106 & 134217727u) + _75), 134217727u)).x);
        _143 = _138 >> 16u;
        _144 = 65535u & _138;
    }
    else
    {
        _143 = 4294967295u;
        _144 = 4294967295u;
    }
    uint _12035;
    if (4294967295u != _144)
    {
        uint _167 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
        uint _168 = min(_167, 999999u);
        uint _179 = asuint(asfloat(view_shifts.Load<uint>((min((min(_167, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
        uint _182 = (_144 << 7u) + _143;
        uint _183 = min(_182, 134217727u);
        uint _186 = asuint(heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_113 + 224u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(_183).x);
        uint _187 = _144 * 12u;
        uint _189 = _187 + _179;
        uint _193 = min(((_189 < _179) ? _187 : _189), 2147483584u) >> 2u;
        float3 _204 = asfloat(uint3(heap_ByteAddressBuffer(_168).Load<uint>(_193 * 4 + 0), heap_ByteAddressBuffer(_168).Load<uint>((_193 + 1u) * 4 + 0), heap_ByteAddressBuffer(_168).Load<uint>((_193 + 2u) * 4 + 0)));
        uint _206 = asuint(_204.x);
        float _207 = _204.y;
        uint _208 = asuint(_207);
        uint _11882;
        uint _11883;
        uint _11884;
        uint _11885;
        uint _11886;
        uint _11887;
        uint _11888;
        uint _11889;
        uint _11890;
        uint _11891;
        uint _11892;
        uint _11893;
        uint _11894;
        uint _11895;
        uint _11896;
        if ((1073741823u < _186) || (!(0.0f <= _207)))
        {
            _11882 = _208;
            _11883 = 0u;
            _11884 = 31u;
            _11885 = 4294967295u;
            _11886 = 0u;
            _11887 = 4294967295u;
            _11888 = 0u;
            _11889 = 4294967295u;
            _11890 = 0u;
            _11891 = 0u;
            _11892 = 3212836864u;
            _11893 = 0u;
            _11894 = 65535u;
            _11895 = 0u;
            _11896 = 0u;
        }
        else
        {
            uint _225 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 160u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _226 = min(_225, 999999u);
            uint _235 = asuint(asfloat(view_shifts.Load<uint>((min((min(_225, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            uint _241 = _206 >> 26u;
            float _245 = 0.5f + float((_206 >> 13u) & 8191u);
            float _247 = 0.5f + float(8191u & _206);
            uint _248 = 76u + _235;
            float _256 = asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_248 < _235) ? 76u : _248), 2147483584u) >> 2u) * 4 + 0));
            uint _257 = 80u + _235;
            float _265 = asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_257 < _235) ? 80u : _257), 2147483584u) >> 2u) * 4 + 0));
            uint _266 = 40u + _235;
            uint _275 = 44u + _235;
            uint _284 = 48u + _235;
            float _293 = _265 + _265;
            float _294 = _256 + _256;
            float _295 = (-0.0f) - _293;
            float _297 = mad(_295, _245, 1.0f);
            float _299 = mad(_294, _247, -1.0f);
            float _302 = mad(asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_266 < _235) ? 40u : _266), 2147483584u) >> 2u) * 4 + 0)), _299, mad(_297, asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_275 < _235) ? 44u : _275), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_284 < _235) ? 48u : _284), 2147483584u) >> 2u) * 4 + 0))));
            uint _303 = 16u + _235;
            uint _311 = 20u + _235;
            uint _320 = 24u + _235;
            uint _329 = 28u + _235;
            uint _338 = 32u + _235;
            uint _346 = 36u + _235;
            float _355 = _302 * _207;
            bool _357 = _207 == 0.0f;
            float _359 = ((_302 == 0.0f) || _357) ? 0.0f : _355;
            float _362 = mad(asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_303 < _235) ? 16u : _303), 2147483584u) >> 2u) * 4 + 0)), _299, mad(_297, asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_311 < _235) ? 20u : _311), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_320 < _235) ? 24u : _320), 2147483584u) >> 2u) * 4 + 0))));
            float _363 = mad(asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_329 < _235) ? 28u : _329), 2147483584u) >> 2u) * 4 + 0)), _299, mad(_297, asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_338 < _235) ? 32u : _338), 2147483584u) >> 2u) * 4 + 0)), asfloat(heap_ByteAddressBuffer(_226).Load<uint>((min(((_346 < _235) ? 36u : _346), 2147483584u) >> 2u) * 4 + 0))));
            float _367 = _362 * _207;
            float _370 = ((_362 == 0.0f) || _357) ? 0.0f : _367;
            float _371 = _363 * _207;
            float _374 = ((_363 == 0.0f) || _357) ? 0.0f : _371;
            float _377 = mad(0.0002441704273223876953125f, float((_186 >> 13u) & 8191u), -1.0f);
            float _380 = mad(0.0002441704273223876953125f, float(8191u & _186), -1.0f);
            uint _382 = 2147483647u & asuint(_377);
            float _385 = 1.0f - abs(_380);
            float _388 = _385 - abs(_377);
            float _390 = 1.0f - abs(_388);
            bool _393 = (0.0f < _390) || (0.0f > _390);
            float _394 = 1.0f / _390;
            float _399 = asfloat(_382) - asfloat(2147483647u & asuint(_380));
            float _407 = asfloat(_393 ? asuint(mad(asfloat(_393 ? asuint(_399) : _382), asfloat(_393 ? asuint(_394) : 0u), 1.0f)) : _382);
            float _408 = 0.785398185253143310546875f * _407;
            float _414 = asfloat(_393 ? asuint((_407 == 0.0f) ? 0.0f : _408) : 0u);
            float _415 = 0.15915493667125701904296875f * _414;
            float _420 = (-0.0f) - _390;
            float _423 = mad(_420, _390, 1.0f);
            float _428 = sqrt(mad(_420, _390, 2.0f));
            float _429 = (-0.0f) - trunc((_414 == 0.0f) ? 0.0f : _415);
            float _430 = mad(_414, 0.15915493667125701904296875f, _429);
            float _432 = _430 - round(_430);
            float _434 = (_430 == 0.0f) ? _430 : _432;
            float _435 = _434 * 6.283185482025146484375f;
            float _438 = abs(_434);
            float _441 = (_438 == 0.25f) ? 0.0f : cos(_435);
            float _443 = _428 * _390;
            float _447 = ((_428 == 0.0f) || (_390 == 0.0f)) ? 0.0f : _443;
            float _450 = (_438 == 0.5f) ? 0.0f : sin(_435);
            float _455 = (-0.0f) - abs(_441);
            float _456 = (0.0f > _380) ? _455 : asfloat(2147483647u & asuint(_441));
            float _459 = _456 * _447;
            bool _461 = _447 == 0.0f;
            float _463 = ((_456 == 0.0f) || _461) ? 0.0f : _459;
            uint _464 = asuint(_463);
            float _467 = (-0.0f) - abs(_450);
            float _468 = (0.0f > _377) ? _467 : asfloat(2147483647u & asuint(_450));
            float _471 = _468 * _447;
            float _474 = ((_468 == 0.0f) || _461) ? 0.0f : _471;
            uint _475 = asuint(_474);
            float _478 = (-0.0f) - abs(_423);
            float _479 = (0.0f > _388) ? _478 : asfloat(2147483647u & asuint(_423));
            uint _480 = asuint(_479);
            bool _481 = 50331648u == (117440512u & asuint(_204.z));
            bool _484 = 0u == (4u & _241);
            uint _556;
            if (_481 ? (!_484) : true)
            {
                _556 = 0u;
            }
            else
            {
                float4 _501 = heap_Buffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 128u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(_183);
                float _502 = _501.x;
                uint _513 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                bool _516 = (_513 >> 31u) != 0u;
                uint _521 = min((_516 ? 606783u : _513), 999999u);
                uint _526 = min(((_516 ? (_513 << 4u) : 0u) + 272u), 2147483584u) >> 2u;
                float4 _539 = asfloat(uint4(heap_ByteAddressBuffer(_521).Load<uint>(_526 * 4 + 0), heap_ByteAddressBuffer(_521).Load<uint>((_526 + 1u) * 4 + 0), heap_ByteAddressBuffer(_521).Load<uint>((_526 + 2u) * 4 + 0), heap_ByteAddressBuffer(_521).Load<uint>((_526 + 3u) * 4 + 0)));
                float _540 = _539.x;
                float _544 = _539.y - _540;
                float _547 = mad(_544, clamp(mad(_502, _539.z, _539.w), 0.0f, 1.0f), _540);
                uint _550 = asuint(_547) | asuint(_502);
                _556 = asuint(((_550 & 2147483647u) == 0u) ? asfloat(_550) : min(_547, _502));
            }
            float _567 = asfloat(((119u < _143) && (1u == (1u & _241))) ? ((_481 && _484) ? 1034147594u : 1017370378u) : _556);
            uint _633;
            uint _634;
            uint _635;
            if (0.0f == _567)
            {
                float _569 = _374 * _374;
                bool _570 = _374 == 0.0f;
                uint _580 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                bool _582 = (_580 >> 31u) != 0u;
                uint _586 = min((_582 ? 606783u : _580), 999999u);
                float _603 = rsqrt(mad(_359, _359, mad(_370, _370, _570 ? 0.0f : _569)));
                float _604 = _374 * _603;
                bool _605 = _603 == 0.0f;
                float _607 = (_570 || _605) ? 0.0f : _604;
                float _608 = _370 * _603;
                float _611 = ((_370 == 0.0f) || _605) ? 0.0f : _608;
                float _612 = _359 * _603;
                float _615 = ((_359 == 0.0f) || _605) ? 0.0f : _612;
                float _616 = (-0.0f) - asfloat(uint2(_592, heap_ByteAddressBuffer(_586).Load<uint>(((min(((_582 ? (_580 << 4u) : 0u) + 96u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y;
                float _617 = _607 * _616;
                bool _619 = _616 == 0.0f;
                float _623 = _611 * _616;
                float _628 = _615 * _616;
                _633 = asuint(((_611 == 0.0f) || _619) ? 0.0f : _623);
                _634 = asuint(((_615 == 0.0f) || _619) ? 0.0f : _628);
                _635 = asuint(((_607 == 0.0f) || _619) ? 0.0f : _617);
            }
            else
            {
                _633 = 0u;
                _634 = 0u;
                _635 = 0u;
            }
            uint _640 = min((((_113 + 896u) >> 5u) << 2u), 2147483584u);
            uint _645 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
            uint _646 = min(_645, 999999u);
            uint _655 = asuint(asfloat(view_shifts.Load<uint>((min((min(_645, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
            float _660 = mad(_567, _463, _370) + asfloat(_633);
            uint _661 = asuint(_660);
            float _663 = mad(_567, _474, _374) + asfloat(_635);
            uint _664 = asuint(_663);
            float _666 = mad(_567, _479, _359) + asfloat(_634);
            uint _667 = asuint(_666);
            uint _670 = 1200u + _655;
            uint _679 = 1204u + _655;
            uint _688 = 1208u + _655;
            uint _697 = 1212u + _655;
            float _705 = asfloat(heap_ByteAddressBuffer(_646).Load<uint>((min(((_697 < _655) ? 1212u : _697), 2147483584u) >> 2u) * 4 + 0));
            uint _706 = 1292u + _655;
            uint _716 = asuint(mad(_705, _660, asfloat(heap_ByteAddressBuffer(_646).Load<uint>((min(((_670 < _655) ? 1200u : _670), 2147483584u) >> 2u) * 4 + 0))));
            uint _718 = asuint(mad(asfloat(heap_ByteAddressBuffer(_646).Load<uint>((min(((_706 < _655) ? 1292u : _706), 2147483584u) >> 2u) * 4 + 0)), _666, asfloat(heap_ByteAddressBuffer(_646).Load<uint>((min(((_688 < _655) ? 1208u : _688), 2147483584u) >> 2u) * 4 + 0))));
            uint _720 = asuint(mad(_705, _663, asfloat(heap_ByteAddressBuffer(_646).Load<uint>((min(((_679 < _655) ? 1204u : _679), 2147483584u) >> 2u) * 4 + 0))));
            uint _723;
            _723 = 0u;
            bool _12898;
            bool _13620;
            uint _721 = 0u;
            uint _725 = _716;
            uint _727 = _720;
            uint _729 = _718;
            float _731;
            float _734;
            float _737;
            bool _743;
            for (;;)
            {
                _731 = asfloat(_725);
                _734 = asfloat(_727);
                _737 = asfloat(_729);
                _743 = (abs(_731) > 1.0f) ? false : ((abs(_734) > 1.0f) ? false : (!(abs(_737) > 1.0f)));
                uint _772;
                if (_743)
                {
                    _772 = 0u;
                }
                else
                {
                    uint _748 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                    uint _749 = min(_748, 999999u);
                    uint _758 = asuint(asfloat(view_shifts.Load<uint>((min((min(_748, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _759 = 1836u + _758;
                    _772 = ((asuint(asfloat(heap_ByteAddressBuffer(_749).Load<uint>((min(((_759 < _758) ? 1836u : _759), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _723) ? 4294967295u : 0u;
                }
                if (4294967295u == _772)
                {
                    uint _724 = _723 + 1u;
                    uint _11817 = _724 << 4u;
                    uint _11818 = _11817 + 1200u;
                    uint _11819 = _11817 + 1292u;
                    uint _11824 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                    uint _11825 = min(_11824, 999999u);
                    uint _11834 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11824, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _11835 = _11818 + _11834;
                    uint _11843 = _11818 + 4u;
                    uint _11844 = _11843 + _11834;
                    uint _11852 = _11818 + 8u;
                    uint _11853 = _11852 + _11834;
                    uint _11861 = _11818 + 12u;
                    uint _11862 = _11861 + _11834;
                    float _11869 = asfloat(heap_ByteAddressBuffer(_11825).Load<uint>((min(((_11862 < _11834) ? _11861 : _11862), 2147483584u) >> 2u) * 4 + 0));
                    uint _11870 = _11819 + _11834;
                    uint _722 = _721 + 1u;
                    if (_722 < 4096u)
                    {
                        _721 = _722;
                        _723 = _724;
                        _725 = asuint(mad(_11869, _660, asfloat(heap_ByteAddressBuffer(_11825).Load<uint>((min(((_11835 < _11834) ? _11818 : _11835), 2147483584u) >> 2u) * 4 + 0))));
                        _727 = asuint(mad(_11869, _663, asfloat(heap_ByteAddressBuffer(_11825).Load<uint>((min(((_11844 < _11834) ? _11843 : _11844), 2147483584u) >> 2u) * 4 + 0))));
                        _729 = asuint(mad(asfloat(heap_ByteAddressBuffer(_11825).Load<uint>((min(((_11870 < _11834) ? _11819 : _11870), 2147483584u) >> 2u) * 4 + 0)), _666, asfloat(heap_ByteAddressBuffer(_11825).Load<uint>((min(((_11853 < _11834) ? _11852 : _11853), 2147483584u) >> 2u) * 4 + 0))));
                        continue;
                    }
                    else
                    {
                        _13620 = true;
                        _12898 = false;
                        break;
                    }
                }
                else
                {
                    _13620 = false;
                    _12898 = true;
                    break;
                }
            }
            bool _12896;
            uint _13048;
            uint _13057;
            uint _13066;
            uint _13075;
            uint _13084;
            uint _13093;
            uint _13102;
            uint _13111;
            uint _13120;
            uint _13129;
            uint _13138;
            uint _13147;
            uint _13156;
            uint _13165;
            uint _13174;
            if (_12898)
            {
                float _774 = mad(_731, 0.5f, 0.5f);
                float _775 = mad(_734, 0.5f, 0.5f);
                float _776 = mad(_737, 0.5f, 0.5f);
                bool _777 = 1.0f < _774;
                bool _778 = 1.0f < _775;
                bool _779 = 1.0f < _776;
                uint _809;
                if (_777 ? false : (_778 ? false : (!_779)))
                {
                    _809 = 65535u;
                }
                else
                {
                    uint _791 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    bool _793 = (_791 >> 31u) != 0u;
                    uint _797 = min((_793 ? 606783u : _791), 999999u);
                    _809 = asuint(asfloat(uint2(_592, heap_ByteAddressBuffer(_797).Load<uint>(((min(((_793 ? (_791 << 4u) : 0u) + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                }
                uint _927;
                if (_777 || (_778 || _779))
                {
                    _927 = _809;
                }
                else
                {
                    bool _812 = 0.0f <= _774;
                    bool _813 = 0.0f <= _775;
                    bool _814 = 0.0f <= _776;
                    bool _815 = 0u != (8u & _241);
                    uint _897;
                    if (_812 ? (_813 ? (_814 ? (!_815) : true) : true) : true)
                    {
                        _897 = _809;
                    }
                    else
                    {
                        uint _825 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                        uint _826 = min(_825, 999999u);
                        uint _835 = asuint(asfloat(view_shifts.Load<uint>((min((min(_825, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        uint _836 = 1032u + _835;
                        uint _854 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        bool _856 = (_854 >> 31u) != 0u;
                        uint _860 = min((_856 ? 606783u : _854), 999999u);
                        float _867 = asfloat(heap_ByteAddressBuffer(_860).Load<uint>((min(((_856 ? (_854 << 4u) : 0u) + 160u), 2147483584u) >> 2u) * 4 + 0));
                        uint _870 = 1052u + (uint(int(float(_723))) << 4u);
                        uint _872 = _870 + _835;
                        float _879 = asfloat(heap_ByteAddressBuffer(_826).Load<uint>((min(((_872 < _835) ? _870 : _872), 2147483584u) >> 2u) * 4 + 0));
                        float _881 = 3.4641015529632568359375f * _867;
                        float _884 = (_867 == 0.0f) ? 0.0f : _881;
                        float _885 = 1.0f / float(asuint(asfloat(heap_ByteAddressBuffer(_826).Load<uint>((min(((_836 < _835) ? 1032u : _836), 2147483584u) >> 2u) * 4 + 0))));
                        float _886 = _884 * _879;
                        float _890 = ((_884 == 0.0f) || (_879 == 0.0f)) ? 0.0f : _886;
                        float _891 = _890 * _885;
                        _897 = asuint(((_890 == 0.0f) || (_885 == 0.0f)) ? 0.0f : _891);
                    }
                    uint _13619;
                    if (_812 && (_813 && (_814 && _815)))
                    {
                        _13619 = _897;
                    }
                    else
                    {
                        uint _909 = asuint(asfloat(table_lists.Load<uint>((min((((_81 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                        bool _911 = (_909 >> 31u) != 0u;
                        uint _915 = min((_911 ? 606783u : _909), 999999u);
                        _13619 = asuint(asfloat(uint2(_592, heap_ByteAddressBuffer(_915).Load<uint>(((min(((_911 ? (_909 << 4u) : 0u) + 160u), 2147483584u) >> 2u) + 1u) * 4 + 0))).y);
                    }
                    _927 = _13619;
                }
                uint _931 = min((((_81 + 448u) >> 5u) << 2u), 2147483584u);
                uint _936 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                bool _938 = (_936 >> 31u) != 0u;
                uint _942 = min((_938 ? 606783u : _936), 999999u);
                uint _954 = asuint(asfloat(uint3(_592, _592, heap_ByteAddressBuffer(_942).Load<uint>(((min(((_938 ? (_936 << 4u) : 0u) + 112u), 2147483584u) >> 2u) + 2u) * 4 + 0))).z);
                uint _959 = min((((_113 + 608u) >> 5u) << 2u), 2147483584u);
                uint _962 = (_664 >> 23u) & 255u;
                bool _968 = _962 == 255u;
                bool _969 = (_664 & 8388607u) == 0u;
                uint _976 = _968 ? 9u : ((_962 == 0u) ? (_969 ? 6u : 7u) : 8u);
                uint _985 = ((!_969) && _968) ? uint((_664 & 4194304u) != 0u) : (((_664 >> 31u) != 0u) ? (11u - _976) : _976);
                uint _990 = (_661 >> 23u) & 255u;
                bool _994 = _990 == 255u;
                bool _995 = (_661 & 8388607u) == 0u;
                uint _1000 = _994 ? 9u : ((_990 == 0u) ? (_995 ? 6u : 7u) : 8u);
                uint _1007 = ((!_995) && _994) ? uint((_661 & 4194304u) != 0u) : (((_661 >> 31u) != 0u) ? (11u - _1000) : _1000);
                uint _1012 = (_667 >> 23u) & 255u;
                bool _1016 = _1012 == 255u;
                bool _1017 = (_667 & 8388607u) == 0u;
                uint _1022 = _1016 ? 9u : ((_1012 == 0u) ? (_1017 ? 6u : 7u) : 8u);
                uint _1029 = ((!_1017) && _1016) ? uint((_667 & 4194304u) != 0u) : (((_667 >> 31u) != 0u) ? (11u - _1022) : _1022);
                uint _4954;
                uint _4955;
                uint _4956;
                uint _4957;
                uint _4958;
                uint _4959;
                uint _4960;
                uint _4961;
                uint _4962;
                uint _4963;
                uint _4964;
                uint _4965;
                uint _4966;
                uint _4967;
                uint _4968;
                uint _4969;
                bool _12900;
                bool _13627;
                if ((((3u >> _985) & 1u) != 0u) || ((((3u >> _1007) & 1u) != 0u) || (((3u >> _1029) & 1u) != 0u)))
                {
                    _4954 = 0u;
                    _4955 = 31u;
                    _4956 = 4294967295u;
                    _4957 = 0u;
                    _4958 = 4294967295u;
                    _4959 = 0u;
                    _4960 = 4294967295u;
                    _4961 = 0u;
                    _4962 = 0u;
                    _4963 = 3212836864u;
                    _4964 = 0u;
                    _4965 = 0u;
                    _4966 = _927;
                    _4967 = 0u;
                    _4968 = 4294967295u;
                    _4969 = 0u;
                    _13627 = _13620;
                    _12900 = true;
                }
                else
                {
                    uint _13368;
                    uint _13374;
                    uint _13380;
                    uint _13386;
                    uint _13392;
                    uint _13398;
                    uint _13404;
                    uint _13410;
                    uint _13416;
                    uint _13422;
                    uint _13428;
                    uint _13434;
                    uint _13440;
                    uint _13446;
                    uint _13452;
                    uint _13458;
                    bool _13626;
                    bool _13651;
                    if ((((516u >> _985) & 1u) != 0u) || ((((516u >> _1007) & 1u) != 0u) || (((516u >> _1029) & 1u) != 0u)))
                    {
                        _13368 = 0u;
                        _13374 = 31u;
                        _13380 = 4294967295u;
                        _13386 = 0u;
                        _13392 = 4294967295u;
                        _13398 = 0u;
                        _13404 = 4294967295u;
                        _13410 = 0u;
                        _13416 = 0u;
                        _13422 = 3212836864u;
                        _13428 = 0u;
                        _13434 = 0u;
                        _13440 = _927;
                        _13446 = 0u;
                        _13452 = 4294967295u;
                        _13458 = 0u;
                        _13626 = _13620;
                        _13651 = true;
                    }
                    else
                    {
                        uint _1048 = (_475 >> 23u) & 255u;
                        bool _1052 = _1048 == 255u;
                        bool _1053 = (_475 & 8388607u) == 0u;
                        uint _1058 = _1052 ? 9u : ((_1048 == 0u) ? (_1053 ? 6u : 7u) : 8u);
                        uint _1065 = ((!_1053) && _1052) ? uint((_475 & 4194304u) != 0u) : (((_475 >> 31u) != 0u) ? (11u - _1058) : _1058);
                        uint _1070 = (_464 >> 23u) & 255u;
                        bool _1074 = _1070 == 255u;
                        bool _1075 = (_464 & 8388607u) == 0u;
                        uint _1080 = _1074 ? 9u : ((_1070 == 0u) ? (_1075 ? 6u : 7u) : 8u);
                        uint _1087 = ((!_1075) && _1074) ? uint((_464 & 4194304u) != 0u) : (((_464 >> 31u) != 0u) ? (11u - _1080) : _1080);
                        uint _1092 = (_480 >> 23u) & 255u;
                        bool _1096 = _1092 == 255u;
                        bool _1097 = (_480 & 8388607u) == 0u;
                        uint _1102 = _1096 ? 9u : ((_1092 == 0u) ? (_1097 ? 6u : 7u) : 8u);
                        uint _1109 = ((!_1097) && _1096) ? uint((_480 & 4194304u) != 0u) : (((_480 >> 31u) != 0u) ? (11u - _1102) : _1102);
                        uint _13367;
                        uint _13373;
                        uint _13379;
                        uint _13385;
                        uint _13391;
                        uint _13397;
                        uint _13403;
                        uint _13409;
                        uint _13415;
                        uint _13421;
                        uint _13427;
                        uint _13433;
                        uint _13439;
                        uint _13445;
                        uint _13451;
                        uint _13457;
                        bool _13625;
                        bool _13650;
                        if ((((3u >> _1065) & 1u) != 0u) || ((((3u >> _1087) & 1u) != 0u) || (((3u >> _1109) & 1u) != 0u)))
                        {
                            _13367 = 0u;
                            _13373 = 31u;
                            _13379 = 4294967295u;
                            _13385 = 0u;
                            _13391 = 4294967295u;
                            _13397 = 0u;
                            _13403 = 4294967295u;
                            _13409 = 0u;
                            _13415 = 0u;
                            _13421 = 3212836864u;
                            _13427 = 0u;
                            _13433 = 0u;
                            _13439 = _927;
                            _13445 = 0u;
                            _13451 = 4294967295u;
                            _13457 = 0u;
                            _13625 = _13620;
                            _13650 = true;
                        }
                        else
                        {
                            uint _13366;
                            uint _13372;
                            uint _13378;
                            uint _13384;
                            uint _13390;
                            uint _13396;
                            uint _13402;
                            uint _13408;
                            uint _13414;
                            uint _13420;
                            uint _13426;
                            uint _13432;
                            uint _13438;
                            uint _13444;
                            uint _13450;
                            uint _13456;
                            bool _13624;
                            bool _13649;
                            if ((((516u >> _1065) & 1u) != 0u) || ((((516u >> _1087) & 1u) != 0u) || (((516u >> _1109) & 1u) != 0u)))
                            {
                                _13366 = 0u;
                                _13372 = 31u;
                                _13378 = 4294967295u;
                                _13384 = 0u;
                                _13390 = 4294967295u;
                                _13396 = 0u;
                                _13402 = 4294967295u;
                                _13408 = 0u;
                                _13414 = 0u;
                                _13420 = 3212836864u;
                                _13426 = 0u;
                                _13432 = 0u;
                                _13438 = _927;
                                _13444 = 0u;
                                _13450 = 4294967295u;
                                _13456 = 0u;
                                _13624 = _13620;
                                _13649 = true;
                            }
                            else
                            {
                                uint _1128 = (0.0f <= asfloat(_927)) ? _927 : 1176256512u;
                                // The root load (header +48, console 0x7fc) is the constant 1: a host query decides an
                                // empty structure.
                                bool _1185 = true;
                                // Site 1's committed hit's fields, which the code after X reads (0 on a miss).
                                uint _q1_contribution = 0u;
                                uint _q1_instance_index = 0u;
                                uint _q1_geometry = 0u;
                                uint _q1_primitive = 0u;
                                uint _4505;
                                uint _4506;
                                uint _4507;
                                uint _4508;
                                uint _4509;
                                uint _4510;
                                uint _4511;
                                uint _4512;
                                uint _4513;
                                uint _4514;
                                uint _4515;
                                uint _4516;
                                uint _4517;
                                uint _4518;
                                uint _4519;
                                bool _12902;
                                bool _13623;
                                if (_1185)
                                {
                                    // Site 1 (console E 0x8b0, X 0x17c8): structure view 0 (scene0), the ray at E: origin
                                    // P + 1e-4 dir (v21 v22 v23, 0x87c-0x88c), direction v7 v8 v9, t min 0, t max v27.
                                    uint _1204 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u));
                                    float _1194 = mad(9.9999997473787516355514526367188e-05f, _479, _666);
                                    float _1196 = mad(9.9999997473787516355514526367188e-05f, _474, _663);
                                    float _1197 = mad(9.9999997473787516355514526367188e-05f, _463, _660);
                                    float _q1_tmax = asfloat(_1128);
                                    bool _q1_traced = (0.0f <= _q1_tmax) && (!isnan(_1197)) && (!isnan(_1196)) && (!isnan(_1194)) && (!isnan(_463)) && (!isnan(_474)) && (!isnan(_479));
                                    if (_q1_traced)
                                    {
                                        RayDesc _q1_ray = {float3(_1197, _1196, _1194), 0.0f, float3(_463, _474, _479), _q1_tmax};
                                        // site 1
                                        _q1.TraceRayInline(scene0, RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 218u, _q1_ray);
                                    }
                                    // The body's accumulators, their values at E (0x7b0-0x878): v15 nearest bit-9 t, v24 its
                                    // instance, v26 least 0x1000 t, v31 0x800 instance + 1, v32 nearest 0x800 t, v35 nearest
                                    // 0x3c000 t, v36 the packed word.
                                    uint _2730 = 1176256512u;
                                    uint _2734 = 31u;
                                    uint _2738 = 1176256512u;
                                    uint _2748 = 0u;
                                    uint _2750 = 1176256512u;
                                    uint _2756 = 1176256512u;
                                    uint _2758 = 0u;
                                    // v17, the walk's iteration count (0 at E).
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
                                        // The title's stop: a pass counted (0x8c0, 0xfdc), the walk left where the
                                        // count has reached the cap s50 (`v_cmp_le_u32 s50, v17` at 0x16cc).
                                        _q1_count += 1u;
                                        if (_954 <= _q1_count)
                                        {
                                            _q1.Abort();
                                            break;
                                        }
                                        // The candidate body (console C 0x12a8, J 0x1594), every lane at its own candidate:
                                        // t v52; the instance's fields through s[30:31] and the triangle's through v25 are
                                        // the candidate's; both pointers are 1, so the test of a pointer 0 (0x12c8-0x12d4)
                                        // passes.
                                        float _3745 = _q1.CandidateTriangleRayT();
                                        uint _3746 = asuint(_3745);
                                        uint _3827 = _q1.CandidateInstanceContributionToHitGroupIndex(); // instance +52 (0x12d8)
                                        uint _3830 = 16777215u & asuint(asfloat(_3827));
                                        // instance +60 (0x130c) the base 0, triangle +48 >> 8 (0x133c): the geometry index.
                                        uint _3929 = (_q1.CandidateGeometryIndex() << 8u) >> 8u;
                                        uint _3931 = _3830 + _3929;
                                        uint _3932 = _3931 * 116u;
                                        uint _3938 = asuint(asfloat(table_lists.Load<uint>((_959 >> 2u) * 4 + 0)));
                                        uint _3946 = asuint(asfloat(view_shifts.Load<uint>((min((min(_3938, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _3947 = _3932 + _3946;
                                        uint _3950 = min(_3938, 999999u);
                                        uint _3957 = asuint(asfloat(heap_ByteAddressBuffer(_3950).Load<uint>((min(((_3947 < _3946) ? _3932 : _3947), 2147483584u) >> 2u) * 4 + 0)));
                                        bool _3959 = 0u == (4096u & _3957);
                                        uint _2731 = _2730;
                                        uint _2735 = _2734;
                                        uint _2749 = _2748;
                                        uint _2751 = _2750;
                                        uint _2757 = _2756;
                                        uint _2759 = _2758;
                                        uint _4224 = 0u;
                                        if (_3959)
                                        {
                                            uint _3960 = 2048u & _3957;
                                            if (0u == _3960)
                                            {
                                                uint _3963 = 245760u & _3957;
                                                if (0u == _3963)
                                                {
                                                    bool _3971 = !(1u == (1u & (_3957 >> 9u)));
                                                    if (!((_3745 < asfloat(_2730)) ? _3971 : true))
                                                    {
                                                        _2735 = 1023u & asuint(asfloat(_q1.CandidateInstanceID())); // instance +48 (0x13e0)
                                                        _2731 = _3746;
                                                    }
                                                    _4224 = _3971 ? 4294967295u : 0u;
                                                }
                                                else
                                                {
                                                    uint _4022 = 131072u & _3957;
                                                    uint _4025 = (_4022 << 14u) | _2758;
                                                    _2759 = _4025;
                                                    if (_3745 < asfloat(_2756))
                                                    {
                                                        if (0u == _4022)
                                                        {
                                                            // instance +60 (0x1470) the base 0, triangle +52 / +56 by kind (0x14b8):
                                                            // the primitive index.
                                                            uint _4142 = _q1.CandidatePrimitiveIndex();
                                                            _2759 = (((_4025 & 2147483648u) | _3931) | (2147450880u & (_4142 << 15u))) | 16384u;
                                                        }
                                                        _2757 = _3746;
                                                    }
                                                }
                                            }
                                            else
                                            {
                                                if (_3745 < asfloat(_2750))
                                                {
                                                    _2749 = 1u + (1023u & asuint(asfloat(_q1.CandidateInstanceID()))); // instance +48 (0x1534)
                                                    _2751 = _3746;
                                                }
                                            }
                                        }
                                        bool _4226 = !_3959;
                                        uint _4229 = _2738 | _3746;
                                        uint _2739 = _4226 ? asuint(((_4229 & 2147483647u) == 0u) ? asfloat(_4229) : min(asfloat(_2738), _3745)) : _2738;
                                        // J (0x1594): v59 -1 commits the candidate.
                                        bool _4240 = 4294967295u == (_4226 ? 0u : _4224);
                                        _2730 = _2731;
                                        _2734 = _2735;
                                        _2738 = _2739;
                                        _2748 = _2749;
                                        _2750 = _2751;
                                        _2756 = _2757;
                                        _2758 = _2759;
                                        if (_4240)
                                        {
                                            _q1.CommitNonOpaqueTriangleHit();
                                        }
                                    }
                                    {
                                        // At X (0x17c8): v33 triangle and v34 instance 1 on a hit, 0 on a miss; v27 the
                                        // committed t, else t max; v28 the hit kind, v29 v30 the barycentrics, else 0; v17 the
                                        // loop's count, which the cap test after X (0x1814) reads; the accumulators.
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
                                        _4505 = _2730;
                                        _4506 = _q1_count;
                                        _4507 = _2734;
                                        _4508 = _2738;
                                        _4509 = _q1_hit ? asuint(_q1_t) : _1128;
                                        _4510 = _q1_hit ? (_q1_front ? 254u : 255u) : 0u;
                                        _4511 = _q1_hit ? asuint(_q1_bary.x) : 0u;
                                        _4512 = _q1_hit ? asuint(_q1_bary.y) : 0u;
                                        _4513 = _2748;
                                        _4514 = _2750;
                                        _4515 = uint(_q1_hit);
                                        _4516 = uint(_q1_hit);
                                        _4517 = _2756;
                                        _4518 = _2758;
                                        _4519 = _1204;
                                        _13623 = _13620;
                                        _12902 = true;
                                    }
                                }
                                else
                                {
                                    _4505 = 1176256512u;
                                    _4506 = 0u;
                                    _4507 = 31u;
                                    _4508 = 1176256512u;
                                    _4509 = _1128;
                                    _4510 = 0u;
                                    _4511 = 0u;
                                    _4512 = 0u;
                                    _4513 = 0u;
                                    _4514 = 1176256512u;
                                    _4515 = 0u;
                                    _4516 = 0u;
                                    _4517 = 1176256512u;
                                    _4518 = 0u;
                                    _4519 = 0u;
                                    _13623 = _13620;
                                    _12902 = true;
                                }
                                uint _13365;
                                uint _13371;
                                uint _13377;
                                uint _13383;
                                uint _13389;
                                uint _13395;
                                uint _13401;
                                uint _13407;
                                uint _13413;
                                uint _13419;
                                uint _13425;
                                uint _13431;
                                uint _13437;
                                uint _13443;
                                uint _13449;
                                uint _13455;
                                bool _13648;
                                if (_12902)
                                {
                                    float _4521 = asfloat(_4509);
                                    uint _4524 = (asfloat(_4505) <= _4521) ? _4507 : 31u;
                                    uint _4529 = uint(asfloat(_4508) <= _4521);
                                    uint _4532 = (asfloat(_4517) < _4521) ? _4518 : 0u;
                                    bool _4533 = 0u != _4515;
                                    bool _4535 = _954 <= _4506;
                                    bool _4536 = 0u != (_4533 ? ((4u > (4u & _4515)) ? 1u : 2u) : 0u);
                                    bool _4537 = !_4536;
                                    uint _13364;
                                    uint _13370;
                                    uint _13376;
                                    uint _13382;
                                    uint _13388;
                                    uint _13394;
                                    uint _13400;
                                    uint _13406;
                                    uint _13412;
                                    uint _13418;
                                    uint _13424;
                                    uint _13430;
                                    uint _13436;
                                    uint _13442;
                                    uint _13448;
                                    uint _13454;
                                    if (_4535 ? false : _4537)
                                    {
                                        _13364 = _4532;
                                        _13370 = _4524;
                                        _13376 = 4294967295u;
                                        _13382 = 0u;
                                        _13388 = 4294967295u;
                                        _13394 = 0u;
                                        _13400 = 4294967295u;
                                        _13406 = 0u;
                                        _13412 = 0u;
                                        _13418 = 3212836864u;
                                        _13424 = 0u;
                                        _13430 = _4529;
                                        _13436 = _4509;
                                        _13442 = _4510;
                                        _13448 = 4294967295u;
                                        _13454 = _4519;
                                    }
                                    else
                                    {
                                        // The committed instance's and triangle's fields (console 0x1844-0x1964).
                                        uint _4546 = uint((uint64_t(_4516 >> 3u) << 6ull) >> 32ull);
                                        bool _4554 = 0u != _4516;
                                        uint _4590 = _q1_contribution; // instance +52 (0x1888)
                                        bool _4595 = _4533 ? (!_4554) : true;
                                        bool _4596 = _4536 ? _4595 : true;
                                        uint _4693;
                                        if (_4535 ? _4595 : _4596)
                                        {
                                            _4693 = 0u;
                                        }
                                        else
                                        {
                                            _4693 = _q1_geometry >> 8u; // instance +60 (0x18b4) the base 0, triangle +48 (0x18e8)
                                        }
                                        uint _4694 = _4693 + (16777215u & asuint(asfloat(_4590)));
                                        uint _4791;
                                        if (_4535 || _4596)
                                        {
                                            _4791 = _4535 ? 1023u : 0u;
                                        }
                                        else
                                        {
                                            _4791 = _q1_geometry >> 8u; // instance +60 (0x1930) the base 0, triangle +48 (0x1964)
                                        }
                                        uint _4792 = 7u & _4515;
                                        uint _13363;
                                        uint _13369;
                                        uint _13375;
                                        uint _13381;
                                        uint _13387;
                                        uint _13393;
                                        uint _13399;
                                        uint _13405;
                                        uint _13411;
                                        uint _13417;
                                        uint _13429;
                                        uint _13435;
                                        uint _13441;
                                        uint _13447;
                                        uint _13453;
                                        if (_4535 || _4537)
                                        {
                                            _13363 = _4532;
                                            _13369 = _4524;
                                            _13375 = _4791;
                                            _13381 = 0u;
                                            _13387 = 4294967295u;
                                            _13393 = _4512;
                                            _13399 = 4294967295u;
                                            _13405 = 0u;
                                            _13411 = _4511;
                                            _13417 = 3212836864u;
                                            _13429 = _4529;
                                            _13435 = _4509;
                                            _13441 = _4510;
                                            _13447 = _4694;
                                            _13453 = _4546;
                                        }
                                        else
                                        {
                                            uint _4833 = _q1_instance_index; // instance +112 (0x19b4)
                                            uint _4940;
                                            if (_4595)
                                            {
                                                _4940 = 4294967295u;
                                            }
                                            else
                                            {
                                                _4940 = _q1_primitive; // instance +60 (0x19e4) the base 0, triangle +52 / +56 (0x1a24)
                                            }
                                            float _4943 = 9.9999997473787516355514526367188e-05f + _4521;
                                            _13363 = _4532;
                                            _13369 = _4524;
                                            _13375 = _4791;
                                            _13381 = (asfloat(_4514) <= _4521) ? _4513 : 0u;
                                            _13387 = 65535u & asuint(asfloat(_4833));
                                            _13393 = _4512;
                                            _13399 = _4940;
                                            _13405 = uint(254u == _4510);
                                            _13411 = _4511;
                                            _13417 = asuint(_4943);
                                            _13429 = _4529;
                                            _13435 = _4509;
                                            _13441 = _4510;
                                            _13447 = _4694;
                                            _13453 = _4546;
                                        }
                                        _13364 = _13363;
                                        _13370 = _13369;
                                        _13376 = _13375;
                                        _13382 = _13381;
                                        _13388 = _13387;
                                        _13394 = _13393;
                                        _13400 = _13399;
                                        _13406 = _13405;
                                        _13412 = _13411;
                                        _13418 = _13417;
                                        _13424 = 1u;
                                        _13430 = _13429;
                                        _13436 = _13435;
                                        _13442 = _13441;
                                        _13448 = _13447;
                                        _13454 = _13453;
                                    }
                                    _13365 = _13364;
                                    _13371 = _13370;
                                    _13377 = _13376;
                                    _13383 = _13382;
                                    _13389 = _13388;
                                    _13395 = _13394;
                                    _13401 = _13400;
                                    _13407 = _13406;
                                    _13413 = _13412;
                                    _13419 = _13418;
                                    _13425 = _13424;
                                    _13431 = _13430;
                                    _13437 = _13436;
                                    _13443 = _13442;
                                    _13449 = _13448;
                                    _13455 = _13454;
                                    _13648 = true;
                                }
                                else
                                {
                                    _13365 = _592;
                                    _13371 = _592;
                                    _13377 = _592;
                                    _13383 = _592;
                                    _13389 = _592;
                                    _13395 = _592;
                                    _13401 = _592;
                                    _13407 = _592;
                                    _13413 = _592;
                                    _13419 = _592;
                                    _13425 = _592;
                                    _13431 = _592;
                                    _13437 = _592;
                                    _13443 = _592;
                                    _13449 = _592;
                                    _13455 = _592;
                                    _13648 = false;
                                }
                                _13366 = _13365;
                                _13372 = _13371;
                                _13378 = _13377;
                                _13384 = _13383;
                                _13390 = _13389;
                                _13396 = _13395;
                                _13402 = _13401;
                                _13408 = _13407;
                                _13414 = _13413;
                                _13420 = _13419;
                                _13426 = _13425;
                                _13432 = _13431;
                                _13438 = _13437;
                                _13444 = _13443;
                                _13450 = _13449;
                                _13456 = _13455;
                                _13624 = _13623;
                                _13649 = _13648;
                            }
                            _13367 = _13366;
                            _13373 = _13372;
                            _13379 = _13378;
                            _13385 = _13384;
                            _13391 = _13390;
                            _13397 = _13396;
                            _13403 = _13402;
                            _13409 = _13408;
                            _13415 = _13414;
                            _13421 = _13420;
                            _13427 = _13426;
                            _13433 = _13432;
                            _13439 = _13438;
                            _13445 = _13444;
                            _13451 = _13450;
                            _13457 = _13456;
                            _13625 = _13624;
                            _13650 = _13649;
                        }
                        _13368 = _13367;
                        _13374 = _13373;
                        _13380 = _13379;
                        _13386 = _13385;
                        _13392 = _13391;
                        _13398 = _13397;
                        _13404 = _13403;
                        _13410 = _13409;
                        _13416 = _13415;
                        _13422 = _13421;
                        _13428 = _13427;
                        _13434 = _13433;
                        _13440 = _13439;
                        _13446 = _13445;
                        _13452 = _13451;
                        _13458 = _13457;
                        _13626 = _13625;
                        _13651 = _13650;
                    }
                    _4954 = _13368;
                    _4955 = _13374;
                    _4956 = _13380;
                    _4957 = _13386;
                    _4958 = _13392;
                    _4959 = _13398;
                    _4960 = _13404;
                    _4961 = _13410;
                    _4962 = _13416;
                    _4963 = _13422;
                    _4964 = _13428;
                    _4965 = _13434;
                    _4966 = _13440;
                    _4967 = _13446;
                    _4968 = _13452;
                    _4969 = _13458;
                    _13627 = _13626;
                    _12900 = _13651;
                }
                uint _13047;
                uint _13056;
                uint _13065;
                uint _13074;
                uint _13083;
                uint _13092;
                uint _13101;
                uint _13110;
                uint _13119;
                uint _13128;
                uint _13137;
                uint _13146;
                uint _13155;
                uint _13164;
                uint _13173;
                bool _13645;
                if (_12900)
                {
                    bool _4970 = 0u == _4964;
                    bool _4971 = 1023u == _4956;
                    uint _7830;
                    uint _7831;
                    uint _7832;
                    uint _7833;
                    uint _7834;
                    bool _12918;
                    bool _13632;
                    if (_4970 ? false : (!_4971))
                    {
                        _7830 = _4965;
                        _7831 = _4966;
                        _7832 = _4967;
                        _7833 = _4968;
                        _7834 = _4969;
                        _13632 = _13627;
                        _12918 = true;
                    }
                    else
                    {
                        uint _4979 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                        bool _4981 = (_4979 >> 31u) != 0u;
                        uint _4985 = min((_4981 ? 606783u : _4979), 999999u);
                        uint _4996 = asuint(asfloat(uint4(_592, _592, _592, heap_ByteAddressBuffer(_4985).Load<uint>(((min(((_4981 ? (_4979 << 4u) : 0u) + 64u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w);
                        uint _13275;
                        uint _13277;
                        uint _13279;
                        uint _13281;
                        uint _13283;
                        bool _13631;
                        bool _13656;
                        if (_484 ? false : true)
                        {
                            _13275 = _4965;
                            _13277 = _4996;
                            _13279 = 0u;
                            _13281 = _4968;
                            _13283 = _4969;
                            _13631 = _13627;
                            _13656 = true;
                        }
                        else
                        {
                            // The root load (header +48, console 0x1acc) is the constant 1.
                            bool _5053 = false;
                            uint _7758;
                            uint _7759;
                            uint _7760;
                            uint _7761;
                            uint _7762;
                            uint _7763;
                            bool _12920;
                            bool _13630;
                            if (_4970 ? _5053 : (_4971 ? _5053 : true))
                            {
                                _7758 = 1176256512u;
                                _7759 = 1176256512u;
                                _7760 = 0u;
                                _7761 = 0u;
                                _7762 = _4968;
                                _7763 = _4969;
                                _13630 = _13627;
                                _12920 = true;
                            }
                            else
                            {
                                // v35 and v37, which the walk overwrites and nothing after X reads on these lanes,
                                // keep their values at E.

                                // Site 2 (console E 0x1b50, X 0x2720): structure view 1 (scene1), the ray at E: origin P (v10 v12 v13),
                                // direction v7 v8 v9, t min 0, t max v26 10000.0.
                                bool _q2_traced = (!isnan(_660)) && (!isnan(_663)) && (!isnan(_666)) && (!isnan(_463)) && (!isnan(_474)) && (!isnan(_479));
                                if (_q2_traced)
                                {
                                    RayDesc _q2_ray = {float3(_660, _663, _666), 0.0f, float3(_463, _474, _479), 10000.0f};
                                    // site 2
                                    _q2.TraceRayInline(scene1, RAY_FLAG_FORCE_NON_OPAQUE, 255u, _q2_ray);
                                }
                                // The body's accumulator v27, the nearest front face's t: 10000.0 at E.
                                uint _6529 = 1176256512u;
                                // v34, the walk's iteration count (0 at E).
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
                                    // The title's stop: a pass counted (0x1b60, 0x226c), the walk left where the count has
                                    // reached the cap s50 (`v_cmp_le_u32 s50, v34` at 0x2644).
                                    _q2_count += 1u;
                                    if (_954 <= _q2_count)
                                    {
                                        _q2.Abort();
                                        break;
                                    }
                                    // The candidate body (console 0x2508-0x2538): every candidate (FORCE_NON_OPAQUE); its t, and the hit kind
                                    // from the denominator's sign and the instance's winding, which the query's front face holds. A front face
                                    // keeps the minimum in v27; a back face commits.
                                    float _7510 = _q2.CandidateTriangleRayT();
                                    uint _q2_kind = _q2.CandidateTriangleFrontFace() ? 254u : 255u;
                                    uint _q2_or = _6529 | asuint(_7510);
                                    if (254u == _q2_kind)
                                    {
                                        _6529 = asuint(((_q2_or & 2147483647u) == 0u) ? asfloat(_q2_or) : min(asfloat(_6529), _7510));
                                    }
                                    else
                                    {
                                        _q2.CommitNonOpaqueTriangleHit();
                                    }
                                }
                                {
                                    // At X (0x2720): v32 the back-face triangle 1 on a hit, 0 on a miss; v26 its t, else 10000.0; v34 the
                                    // loop's count, which the cap test after X (0x2724) reads; v27.
                                    bool _q2_hit = false;
                                    float _q2_t = 0.0f;
                                    if (_q2_traced)
                                    {
                                        _q2_hit = _q2.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                        _q2_t = _q2.CommittedRayT();
                                    }
                                    _7758 = _q2_hit ? asuint(_q2_t) : 1176256512u;
                                    _7759 = _6529;
                                    _7761 = _q2_count;
                                    _7760 = uint(_q2_hit);
                                    _7762 = _4968;
                                    _7763 = _4969;
                                    _13630 = _13627;
                                    _12920 = true;
                                }
                            }
                            uint _13274;
                            uint _13276;
                            uint _13278;
                            uint _13280;
                            uint _13282;
                            bool _13655;
                            if (_12920)
                            {
                                bool _7764 = 0u != _7760;
                                bool _7765 = _954 <= _7761;
                                uint _7819;
                                uint _7820;
                                if (_7764 ? false : (!_7765))
                                {
                                    _7819 = 0u;
                                    _7820 = 0u;
                                }
                                else
                                {
                                    uint _7772 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                                    bool _7774 = (_7772 >> 31u) != 0u;
                                    uint _7777 = _7774 ? (_7772 << 4u) : 0u;
                                    uint _7778 = min((_7774 ? 606783u : _7772), 999999u);
                                    float4 _7787 = asfloat(uint4(_592, _592, _592, heap_ByteAddressBuffer(_7778).Load<uint>(((min((_7777 + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                    float _7788 = _7787.w;
                                    float _7799 = asfloat(_7758);
                                    float _7800 = asfloat(_7759);
                                    float _7802 = 0.001000000047497451305389404296875f - _7788;
                                    float _7804 = 0.001000000047497451305389404296875f + _7788;
                                    float _7805 = 0.001000000047497451305389404296875f - asfloat(uint4(_592, _592, _592, heap_ByteAddressBuffer(_7778).Load<uint>(((min((_7777 + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                    bool _7806 = _7802 < _7799;
                                    bool _7807 = _7804 > _7800;
                                    bool _7808 = _7799 >= _7805;
                                    bool _7815 = (_7799 < _7800) ? (_7806 ? (_7807 || _7808) : _7808) : (_7806 && _7807);
                                    _7819 = uint(_7764 ? _7808 : (_7765 && _7808));
                                    _7820 = (_7764 ? _7815 : (_7765 && _7815)) ? 4294967295u : 0u;
                                }
                                bool _7821 = 4294967295u == _7820;
                                _13274 = uint(_7821 && (0u != _7819));
                                _13276 = _4996;
                                _13278 = uint(_7821);
                                _13280 = _7762;
                                _13282 = _7763;
                                _13655 = true;
                            }
                            else
                            {
                                _13274 = _592;
                                _13276 = _592;
                                _13278 = _592;
                                _13280 = _592;
                                _13282 = _592;
                                _13655 = false;
                            }
                            _13275 = _13274;
                            _13277 = _13276;
                            _13279 = _13278;
                            _13281 = _13280;
                            _13283 = _13282;
                            _13631 = _13630;
                            _13656 = _13655;
                        }
                        _7830 = _13275;
                        _7831 = _13277;
                        _7832 = _13279;
                        _7833 = _13281;
                        _7834 = _13283;
                        _13632 = _13631;
                        _12918 = _13656;
                    }
                    uint _13046;
                    uint _13055;
                    uint _13064;
                    uint _13073;
                    uint _13082;
                    uint _13091;
                    uint _13100;
                    uint _13109;
                    uint _13118;
                    uint _13127;
                    uint _13136;
                    uint _13145;
                    uint _13154;
                    uint _13163;
                    uint _13172;
                    bool _13644;
                    if (_12918)
                    {
                        uint _10691;
                        uint _10692;
                        bool _12930;
                        bool _13637;
                        if (_4970 || _4971)
                        {
                            _10691 = _7831;
                            _10692 = _7832;
                            _13637 = _13632;
                            _12930 = true;
                        }
                        else
                        {
                            uint _7836 = 16383u & _7833;
                            uint _7838 = _7836 * 116u;
                            uint _7843 = asuint(asfloat(table_lists.Load<uint>((_959 >> 2u) * 4 + 0)));
                            uint _7851 = asuint(asfloat(view_shifts.Load<uint>((min((min(_7843, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                            uint _7852 = _7838 + _7851;
                            uint _7855 = min(_7843, 999999u);
                            uint _7865 = (4290772992u > asuint(asfloat(heap_ByteAddressBuffer(_7855).Load<uint>((min(((_7852 < _7851) ? _7838 : _7852), 2147483584u) >> 2u) * 4 + 0)))) ? _7836 : 65535u;
                            uint _13192;
                            uint _13194;
                            bool _13636;
                            bool _13661;
                            if (_484)
                            {
                                // The root load (header +48, console 0x283c) is the constant 1.
                                bool _7915 = true;
                                uint _10619;
                                uint _10620;
                                uint _10621;
                                uint _10622;
                                bool _12932;
                                bool _13635;
                                if (_7915)
                                {

                                    // Site 3 (console E 0x28c0, X 0x3490): structure view 1 (scene1), the ray at E: origin P (v10 v12 v13),
                                    // direction v7 v8 v9, t min 0, t max v28 10000.0.
                                    bool _q3_traced = (!isnan(_660)) && (!isnan(_663)) && (!isnan(_666)) && (!isnan(_463)) && (!isnan(_474)) && (!isnan(_479));
                                    if (_q3_traced)
                                    {
                                        RayDesc _q3_ray = {float3(_660, _663, _666), 0.0f, float3(_463, _474, _479), 10000.0f};
                                        // site 3
                                        _q3.TraceRayInline(scene1, RAY_FLAG_FORCE_NON_OPAQUE, 255u, _q3_ray);
                                    }
                                    // The body's accumulator v29, the nearest front face's t: 10000.0 at E.
                                    uint _9390 = 1176256512u;
                                    // v35, the walk's iteration count (0 at E).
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
                                        // The title's stop: a pass counted (0x28d0, 0x2fdc), the walk left where the count
                                        // has reached the cap s50 (`v_cmp_le_u32 s50, v35` at 0x33b4).
                                        _q3_count += 1u;
                                        if (_954 <= _q3_count)
                                        {
                                            _q3.Abort();
                                            break;
                                        }
                                        // The candidate body (console 0x3278-0x32a8): every candidate (FORCE_NON_OPAQUE); its t, and the hit kind
                                        // from the denominator's sign and the instance's winding, which the query's front face holds. A front face
                                        // keeps the minimum in v29; a back face commits.
                                        float _10371 = _q3.CandidateTriangleRayT();
                                        uint _q3_kind = _q3.CandidateTriangleFrontFace() ? 254u : 255u;
                                        uint _q3_or = _9390 | asuint(_10371);
                                        if (254u == _q3_kind)
                                        {
                                            _9390 = asuint(((_q3_or & 2147483647u) == 0u) ? asfloat(_q3_or) : min(asfloat(_9390), _10371));
                                        }
                                        else
                                        {
                                            _q3.CommitNonOpaqueTriangleHit();
                                        }
                                    }
                                    {
                                        // At X (0x3490): v36 the back-face triangle 1 on a hit, 0 on a miss; v28 its t, else 10000.0; v35 the
                                        // loop's count, which the cap test after X (0x3494) reads; v29.
                                        bool _q3_hit = false;
                                        float _q3_t = 0.0f;
                                        if (_q3_traced)
                                        {
                                            _q3_hit = _q3.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                            _q3_t = _q3.CommittedRayT();
                                        }
                                        _10619 = _q3_hit ? asuint(_q3_t) : 1176256512u;
                                        _10620 = _9390;
                                        _10621 = _q3_count;
                                        _10622 = uint(_q3_hit);
                                        _13635 = _13632;
                                        _12932 = true;
                                    }
                                }
                                else
                                {
                                    _10619 = 1176256512u;
                                    _10620 = 1176256512u;
                                    _10621 = 0u;
                                    _10622 = 0u;
                                    _13635 = _13632;
                                    _12932 = true;
                                }
                                uint _13191;
                                uint _13193;
                                bool _13660;
                                if (_12932)
                                {
                                    bool _10623 = 0u != _10622;
                                    bool _10624 = _954 <= _10621;
                                    uint _10688;
                                    if (_10623 ? false : (!_10624))
                                    {
                                        _10688 = 0u;
                                    }
                                    else
                                    {
                                        uint _10631 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                                        bool _10633 = (_10631 >> 31u) != 0u;
                                        uint _10637 = min((_10633 ? 606783u : _10631), 999999u);
                                        float4 _10646 = asfloat(uint4(_592, _592, _592, heap_ByteAddressBuffer(_10637).Load<uint>(((min(((_10633 ? (_10631 << 4u) : 0u) + 448u), 2147483584u) >> 2u) + 3u) * 4 + 0)));
                                        float _10647 = _10646.w;
                                        float _10648 = asfloat(_4963);
                                        float _10649 = _10648 - _10647;
                                        float _10650 = _10647 + _10648;
                                        float _10651 = asfloat(_10619);
                                        bool _10652 = _10649 < _10651;
                                        float _10653 = asfloat(_10620);
                                        bool _10654 = _10650 > _10653;
                                        bool _10655 = _10652 && _10654;
                                        uint _13195;
                                        if (_10623 ? _10655 : (_10624 ? _10655 : true))
                                        {
                                            _13195 = 4294967295u;
                                        }
                                        else
                                        {
                                            uint _10662 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                                            bool _10664 = (_10662 >> 31u) != 0u;
                                            uint _10668 = min((_10664 ? 606783u : _10662), 999999u);
                                            float _10680 = _10648 - asfloat(uint4(_592, _592, _592, heap_ByteAddressBuffer(_10668).Load<uint>(((min(((_10664 ? (_10662 << 4u) : 0u) + 480u), 2147483584u) >> 2u) + 3u) * 4 + 0))).w;
                                            bool _10682 = (_10651 < _10653) && (_10651 >= _10680);
                                            bool _10684 = _10652 ? (_10654 ? false : _10682) : _10682;
                                            _13195 = (_10623 ? _10684 : (_10624 && _10684)) ? 4294967295u : 0u;
                                        }
                                        _10688 = _13195;
                                    }
                                    _13191 = _7865;
                                    _13193 = uint(4294967295u == _10688);
                                    _13660 = true;
                                }
                                else
                                {
                                    _13191 = _592;
                                    _13193 = _592;
                                    _13660 = false;
                                }
                                _13192 = _13191;
                                _13194 = _13193;
                                _13636 = _13635;
                                _13661 = _13660;
                            }
                            else
                            {
                                _13192 = _7865;
                                _13194 = 0u;
                                _13636 = _13632;
                                _13661 = true;
                            }
                            _10691 = _13192;
                            _10692 = _13194;
                            _13637 = _13636;
                            _12930 = _13661;
                        }
                        uint _13045;
                        uint _13054;
                        uint _13063;
                        uint _13072;
                        uint _13081;
                        uint _13090;
                        uint _13099;
                        uint _13108;
                        uint _13117;
                        uint _13126;
                        uint _13135;
                        uint _13144;
                        uint _13153;
                        uint _13162;
                        uint _13171;
                        bool _13643;
                        if (_12930)
                        {
                            uint _13044;
                            uint _13053;
                            uint _13062;
                            uint _13071;
                            uint _13080;
                            uint _13089;
                            uint _13098;
                            uint _13107;
                            uint _13116;
                            uint _13125;
                            uint _13134;
                            uint _13143;
                            uint _13152;
                            uint _13161;
                            uint _13170;
                            bool _13642;
                            if (0u != _4964)
                            {
                                uint _10697 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                uint _10698 = min(_10697, 999999u);
                                uint _10707 = asuint(asfloat(view_shifts.Load<uint>((min((min(_10697, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                uint _10708 = 1588u + _10707;
                                uint _10717 = 1592u + _10707;
                                uint _10726 = 1596u + _10707;
                                uint _10735 = 1600u + _10707;
                                float _10743 = asfloat(heap_ByteAddressBuffer(_10698).Load<uint>((min(((_10735 < _10707) ? 1600u : _10735), 2147483584u) >> 2u) * 4 + 0));
                                uint _10744 = 1680u + _10707;
                                float _10753 = asfloat(_4963);
                                float _10754 = mad(_10753, _463, _660);
                                float _10755 = mad(_10753, _474, _663);
                                float _10756 = mad(_10753, _479, _666);
                                float _10757 = mad(-0.25f, _463, _10754);
                                float _10759 = mad(-0.25f, _474, _10755);
                                float _10760 = mad(-0.25f, _479, _10756);
                                uint _10762 = asuint(mad(_10743, _10759, asfloat(heap_ByteAddressBuffer(_10698).Load<uint>((min(((_10717 < _10707) ? 1592u : _10717), 2147483584u) >> 2u) * 4 + 0))));
                                uint _10764 = asuint(mad(asfloat(heap_ByteAddressBuffer(_10698).Load<uint>((min(((_10744 < _10707) ? 1680u : _10744), 2147483584u) >> 2u) * 4 + 0)), _10760, asfloat(heap_ByteAddressBuffer(_10698).Load<uint>((min(((_10726 < _10707) ? 1596u : _10726), 2147483584u) >> 2u) * 4 + 0))));
                                uint _10766 = asuint(mad(_10743, _10757, asfloat(heap_ByteAddressBuffer(_10698).Load<uint>((min(((_10708 < _10707) ? 1588u : _10708), 2147483584u) >> 2u) * 4 + 0))));
                                uint _10769;
                                _10769 = 0u;
                                bool _12942;
                                bool _13638;
                                uint _10767 = 0u;
                                uint _10771 = _10764;
                                uint _10773 = _10762;
                                uint _10775 = _10766;
                                float _10777;
                                float _10780;
                                float _10783;
                                uint _10786;
                                uint _10787;
                                uint _10788;
                                bool _10791;
                                for (;;)
                                {
                                    _10777 = asfloat(_10775);
                                    _10780 = asfloat(_10773);
                                    _10783 = asfloat(_10771);
                                    _10786 = 2147483647u & _10775;
                                    _10787 = 2147483647u & _10773;
                                    _10788 = 2147483647u & _10771;
                                    _10791 = (abs(_10777) >= 1.0f) ? false : ((abs(_10780) >= 1.0f) ? false : (!(abs(_10783) >= 1.0f)));
                                    uint _10820;
                                    if (_10791)
                                    {
                                        _10820 = 0u;
                                    }
                                    else
                                    {
                                        uint _10796 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                        uint _10797 = min(_10796, 999999u);
                                        uint _10806 = asuint(asfloat(view_shifts.Load<uint>((min((min(_10796, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _10807 = 1840u + _10806;
                                        _10820 = ((asuint(asfloat(heap_ByteAddressBuffer(_10797).Load<uint>((min(((_10807 < _10806) ? 1840u : _10807), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _10769) ? 4294967295u : 0u;
                                    }
                                    if (4294967295u == _10820)
                                    {
                                        uint _10770 = _10769 + 1u;
                                        uint _11752 = _10770 << 4u;
                                        uint _11753 = _11752 + 1588u;
                                        uint _11754 = _11752 + 1680u;
                                        uint _11759 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                        uint _11760 = min(_11759, 999999u);
                                        uint _11769 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11759, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _11770 = _11753 + _11769;
                                        uint _11778 = _11753 + 4u;
                                        uint _11779 = _11778 + _11769;
                                        uint _11787 = _11753 + 8u;
                                        uint _11788 = _11787 + _11769;
                                        uint _11796 = _11753 + 12u;
                                        uint _11797 = _11796 + _11769;
                                        float _11804 = asfloat(heap_ByteAddressBuffer(_11760).Load<uint>((min(((_11797 < _11769) ? _11796 : _11797), 2147483584u) >> 2u) * 4 + 0));
                                        uint _11805 = _11754 + _11769;
                                        uint _10768 = _10767 + 1u;
                                        if (_10768 < 4096u)
                                        {
                                            _10767 = _10768;
                                            _10769 = _10770;
                                            _10771 = asuint(mad(asfloat(heap_ByteAddressBuffer(_11760).Load<uint>((min(((_11805 < _11769) ? _11754 : _11805), 2147483584u) >> 2u) * 4 + 0)), _10760, asfloat(heap_ByteAddressBuffer(_11760).Load<uint>((min(((_11788 < _11769) ? _11787 : _11788), 2147483584u) >> 2u) * 4 + 0))));
                                            _10773 = asuint(mad(_11804, _10759, asfloat(heap_ByteAddressBuffer(_11760).Load<uint>((min(((_11779 < _11769) ? _11778 : _11779), 2147483584u) >> 2u) * 4 + 0))));
                                            _10775 = asuint(mad(_11804, _10757, asfloat(heap_ByteAddressBuffer(_11760).Load<uint>((min(((_11770 < _11769) ? _11753 : _11770), 2147483584u) >> 2u) * 4 + 0))));
                                            continue;
                                        }
                                        else
                                        {
                                            _13638 = true;
                                            _12942 = false;
                                            break;
                                        }
                                    }
                                    else
                                    {
                                        _13638 = false;
                                        _12942 = true;
                                        break;
                                    }
                                }
                                uint _13043;
                                uint _13052;
                                uint _13061;
                                uint _13070;
                                uint _13079;
                                uint _13088;
                                uint _13097;
                                uint _13106;
                                uint _13115;
                                uint _13124;
                                uint _13133;
                                uint _13142;
                                uint _13151;
                                uint _13160;
                                uint _13169;
                                bool _13641;
                                if (_12942)
                                {
                                    if (!((1.0f < asfloat(_10786)) || ((1.0f < asfloat(_10787)) || (1.0f < asfloat(_10788)))))
                                    {
                                        uint _10834 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                        uint _10835 = min(_10834, 999999u);
                                        uint _10844 = asuint(asfloat(view_shifts.Load<uint>((min((min(_10834, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _10845 = 1420u + _10844;
                                        uint _10854 = asuint(asfloat(heap_ByteAddressBuffer(_10835).Load<uint>((min(((_10845 < _10844) ? 1420u : _10845), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _10855 = 1424u + _10844;
                                        uint _10864 = asuint(asfloat(heap_ByteAddressBuffer(_10835).Load<uint>((min(((_10855 < _10844) ? 1424u : _10855), 2147483584u) >> 2u) * 4 + 0)));
                                        float _10865 = mad(_10783, 0.5f, 0.5f);
                                        float _10866 = mad(_10777, 0.5f, 0.5f);
                                        float _10867 = float(_10864);
                                        float _10868 = float(_10854);
                                        float _10871 = _10867 * _10865;
                                        float _10875 = ((_10867 == 0.0f) || (_10865 == 0.0f)) ? 0.0f : _10871;
                                        float _10876 = mad(_10780, 0.5f, 0.5f);
                                        uint _10878 = uint(int(mad(_10867, _10865, -0.5f)));
                                        float _10880 = _10868 * _10876;
                                        bool _10881 = _10868 == 0.0f;
                                        float _10884 = (_10881 || (_10876 == 0.0f)) ? 0.0f : _10880;
                                        uint _10885 = uint(int(mad(_10868, _10866, -0.5f)));
                                        float _10886 = _10868 * _10866;
                                        float _10889 = (_10881 || (_10866 == 0.0f)) ? 0.0f : _10886;
                                        uint _10890 = uint(int(mad(_10868, _10876, -0.5f)));
                                        uint _11096;
                                        uint _10896;
                                        uint _10898;
                                        uint _10900;
                                        uint _10902;
                                        uint _10891 = 0u;
                                        uint _10893 = 0u;
                                        uint _10895 = 4294967295u;
                                        uint _10897 = 4294967295u;
                                        uint _10899 = 4294967295u;
                                        uint _10901 = 0u;
                                        bool _10904;
                                        uint _10905;
                                        bool _10906;
                                        bool _10907;
                                        bool _10909;
                                        for (;;)
                                        {
                                            _10904 = _10854 <= _10890;
                                            _10905 = (_10893 >> 2u) + _10885;
                                            _10906 = _10864 <= _10878;
                                            _10907 = _10854 <= _10905;
                                            _10909 = _10904 || (_10906 || _10907);
                                            uint _10965;
                                            uint _10966;
                                            uint _10967;
                                            uint _10968;
                                            if (_10909)
                                            {
                                                _10965 = _10895;
                                                _10966 = _10897;
                                                _10967 = _10899;
                                                _10968 = _10901;
                                            }
                                            else
                                            {
                                                uint _13187;
                                                uint _13188;
                                                uint _13189;
                                                uint _13190;
                                                if (int(4294967295u) < int((_10878 | _10905) | _10890))
                                                {
                                                    float _10914 = 0.5f - _10884;
                                                    float _10916 = 0.5f - _10889;
                                                    float _10917 = 0.5f - _10875;
                                                    float _10918 = _10914 + float(int(_10890));
                                                    float _10920 = _10916 + float(int(_10905));
                                                    float _10921 = _10918 * _10918;
                                                    bool _10922 = _10918 == 0.0f;
                                                    float _10924 = _10917 + float(int(_10878));
                                                    float _10927 = rsqrt(mad(_10924, _10924, mad(_10920, _10920, _10922 ? 0.0f : _10921)));
                                                    float _10928 = _10927 * _10918;
                                                    bool _10929 = _10927 == 0.0f;
                                                    float _10931 = (_10929 || _10922) ? 0.0f : _10928;
                                                    float _10932 = _10927 * _10920;
                                                    float _10936 = _10927 * _10924;
                                                    float _10940 = (-0.0f) - _474;
                                                    float _10941 = _10940 * _10931;
                                                    float _10946 = (-0.0f) - _463;
                                                    float _10948 = (-0.0f) - _479;
                                                    float _10950 = clamp(mad((_10929 || (_10924 == 0.0f)) ? 0.0f : _10936, _10948, mad(_10946, (_10929 || (_10920 == 0.0f)) ? 0.0f : _10932, ((_10940 == 0.0f) || (_10931 == 0.0f)) ? 0.0f : _10941)), 0.0f, 1.0f);
                                                    uint _10951 = asuint(_10950);
                                                    float _10952 = asfloat(_10901);
                                                    bool _10953 = _10950 > _10952;
                                                    _13187 = _10953 ? _10878 : _10895;
                                                    _13188 = _10953 ? _10890 : _10897;
                                                    _13189 = _10953 ? _10905 : _10899;
                                                    _13190 = asuint((((_10951 | _10901) & 2147483647u) == 0u) ? asfloat(_10951 & _10901) : max(_10950, _10952));
                                                }
                                                else
                                                {
                                                    _13187 = _10895;
                                                    _13188 = _10897;
                                                    _13189 = _10899;
                                                    _13190 = _10901;
                                                }
                                                _10965 = _13187;
                                                _10966 = _13188;
                                                _10967 = _13189;
                                                _10968 = _13190;
                                            }
                                            uint _10969 = 1u + _10878;
                                            bool _10970 = _10864 <= _10969;
                                            uint _11028;
                                            uint _11029;
                                            uint _11030;
                                            uint _11031;
                                            if (_10904 || (_10907 || _10970))
                                            {
                                                _11028 = _10965;
                                                _11029 = _10966;
                                                _11030 = _10967;
                                                _11031 = _10968;
                                            }
                                            else
                                            {
                                                uint _13183;
                                                uint _13184;
                                                uint _13185;
                                                uint _13186;
                                                if (int(4294967295u) < int((_10969 | _10905) | _10890))
                                                {
                                                    float _10977 = 0.5f - _10884;
                                                    float _10979 = 0.5f - _10889;
                                                    float _10980 = 0.5f - _10875;
                                                    float _10981 = _10977 + float(int(_10890));
                                                    float _10983 = _10979 + float(int(_10905));
                                                    float _10984 = _10981 * _10981;
                                                    bool _10985 = _10981 == 0.0f;
                                                    float _10987 = _10980 + float(int(_10969));
                                                    float _10990 = rsqrt(mad(_10987, _10987, mad(_10983, _10983, _10985 ? 0.0f : _10984)));
                                                    float _10991 = _10990 * _10981;
                                                    bool _10992 = _10990 == 0.0f;
                                                    float _10994 = (_10992 || _10985) ? 0.0f : _10991;
                                                    float _10995 = _10990 * _10983;
                                                    float _10999 = _10990 * _10987;
                                                    float _11003 = (-0.0f) - _474;
                                                    float _11004 = _11003 * _10994;
                                                    float _11009 = (-0.0f) - _463;
                                                    float _11011 = (-0.0f) - _479;
                                                    float _11013 = clamp(mad((_10992 || (_10987 == 0.0f)) ? 0.0f : _10999, _11011, mad(_11009, (_10992 || (_10983 == 0.0f)) ? 0.0f : _10995, ((_11003 == 0.0f) || (_10994 == 0.0f)) ? 0.0f : _11004)), 0.0f, 1.0f);
                                                    uint _11014 = asuint(_11013);
                                                    float _11015 = asfloat(_10968);
                                                    bool _11016 = _11013 > _11015;
                                                    _13183 = _11016 ? _10969 : _10965;
                                                    _13184 = _11016 ? _10890 : _10966;
                                                    _13185 = _11016 ? _10905 : _10967;
                                                    _13186 = asuint((((_11014 | _10968) & 2147483647u) == 0u) ? asfloat(_11014 & _10968) : max(_11013, _11015));
                                                }
                                                else
                                                {
                                                    _13183 = _10965;
                                                    _13184 = _10966;
                                                    _13185 = _10967;
                                                    _13186 = _10968;
                                                }
                                                _11028 = _13183;
                                                _11029 = _13184;
                                                _11030 = _13185;
                                                _11031 = _13186;
                                            }
                                            uint _11032 = 1u + _10890;
                                            bool _11034 = _10854 <= _11032;
                                            uint _11092;
                                            uint _11093;
                                            uint _11094;
                                            uint _11095;
                                            if (_10906 || (_10907 || _11034))
                                            {
                                                _11092 = _11028;
                                                _11093 = _11029;
                                                _11094 = _11030;
                                                _11095 = _11031;
                                            }
                                            else
                                            {
                                                uint _13179;
                                                uint _13180;
                                                uint _13181;
                                                uint _13182;
                                                if (int(4294967295u) < int((_10878 | _10905) | _11032))
                                                {
                                                    float _11041 = 0.5f - _10884;
                                                    float _11043 = 0.5f - _10889;
                                                    float _11044 = 0.5f - _10875;
                                                    float _11045 = _11041 + float(int(_11032));
                                                    float _11047 = _11043 + float(int(_10905));
                                                    float _11048 = _11045 * _11045;
                                                    bool _11049 = _11045 == 0.0f;
                                                    float _11051 = _11044 + float(int(_10878));
                                                    float _11054 = rsqrt(mad(_11051, _11051, mad(_11047, _11047, _11049 ? 0.0f : _11048)));
                                                    float _11055 = _11054 * _11045;
                                                    bool _11056 = _11054 == 0.0f;
                                                    float _11058 = (_11056 || _11049) ? 0.0f : _11055;
                                                    float _11059 = _11054 * _11047;
                                                    float _11063 = _11054 * _11051;
                                                    float _11067 = (-0.0f) - _474;
                                                    float _11068 = _11067 * _11058;
                                                    float _11073 = (-0.0f) - _463;
                                                    float _11075 = (-0.0f) - _479;
                                                    float _11077 = clamp(mad((_11056 || (_11051 == 0.0f)) ? 0.0f : _11063, _11075, mad(_11073, (_11056 || (_11047 == 0.0f)) ? 0.0f : _11059, ((_11067 == 0.0f) || (_11058 == 0.0f)) ? 0.0f : _11068)), 0.0f, 1.0f);
                                                    uint _11078 = asuint(_11077);
                                                    float _11079 = asfloat(_11031);
                                                    bool _11080 = _11077 > _11079;
                                                    _13179 = _11080 ? _10878 : _11028;
                                                    _13180 = _11080 ? _11032 : _11029;
                                                    _13181 = _11080 ? _10905 : _11030;
                                                    _13182 = asuint((((_11078 | _11031) & 2147483647u) == 0u) ? asfloat(_11078 & _11031) : max(_11077, _11079));
                                                }
                                                else
                                                {
                                                    _13179 = _11028;
                                                    _13180 = _11029;
                                                    _13181 = _11030;
                                                    _13182 = _11031;
                                                }
                                                _11092 = _13179;
                                                _11093 = _13180;
                                                _11094 = _13181;
                                                _11095 = _13182;
                                            }
                                            _11096 = (_10893 + 1u) + 1u;
                                            if (_10907 || (_10970 || _11034))
                                            {
                                                _10896 = _11092;
                                                _10898 = _11093;
                                                _10900 = _11094;
                                                _10902 = _11095;
                                            }
                                            else
                                            {
                                                uint _13175;
                                                uint _13176;
                                                uint _13177;
                                                uint _13178;
                                                if (int(4294967295u) < int((_10969 | _10905) | _11032))
                                                {
                                                    float _11103 = 0.5f - _10884;
                                                    float _11105 = 0.5f - _10889;
                                                    float _11106 = 0.5f - _10875;
                                                    float _11107 = _11103 + float(int(_11032));
                                                    float _11109 = _11105 + float(int(_10905));
                                                    float _11110 = _11107 * _11107;
                                                    bool _11111 = _11107 == 0.0f;
                                                    float _11113 = _11106 + float(int(_10969));
                                                    float _11116 = rsqrt(mad(_11113, _11113, mad(_11109, _11109, _11111 ? 0.0f : _11110)));
                                                    float _11117 = _11116 * _11107;
                                                    bool _11118 = _11116 == 0.0f;
                                                    float _11120 = (_11118 || _11111) ? 0.0f : _11117;
                                                    float _11121 = _11116 * _11109;
                                                    float _11125 = _11116 * _11113;
                                                    float _11129 = (-0.0f) - _474;
                                                    float _11130 = _11129 * _11120;
                                                    float _11135 = (-0.0f) - _463;
                                                    float _11137 = (-0.0f) - _479;
                                                    float _11139 = clamp(mad((_11118 || (_11113 == 0.0f)) ? 0.0f : _11125, _11137, mad(_11135, (_11118 || (_11109 == 0.0f)) ? 0.0f : _11121, ((_11129 == 0.0f) || (_11120 == 0.0f)) ? 0.0f : _11130)), 0.0f, 1.0f);
                                                    uint _11140 = asuint(_11139);
                                                    float _11141 = asfloat(_11095);
                                                    bool _11142 = _11139 > _11141;
                                                    _13175 = _11142 ? _10969 : _11092;
                                                    _13176 = _11142 ? _11032 : _11093;
                                                    _13177 = _11142 ? _10905 : _11094;
                                                    _13178 = asuint((((_11140 | _11095) & 2147483647u) == 0u) ? asfloat(_11140 & _11095) : max(_11139, _11141));
                                                }
                                                else
                                                {
                                                    _13175 = _11092;
                                                    _13176 = _11093;
                                                    _13177 = _11094;
                                                    _13178 = _11095;
                                                }
                                                _10896 = _13175;
                                                _10898 = _13176;
                                                _10900 = _13177;
                                                _10902 = _13178;
                                            }
                                            uint _10894 = (_11096 + 1u) + 1u;
                                            uint _10892 = _10891 + 1u;
                                            if ((_10894 == 8u) || (_10892 >= 4096u))
                                            {
                                                break;
                                            }
                                            else
                                            {
                                                _10891 = _10892;
                                                _10893 = _10894;
                                                _10895 = _10896;
                                                _10897 = _10898;
                                                _10899 = _10900;
                                                _10901 = _10902;
                                                continue;
                                            }
                                        }
                                        if (4294967295u != _10900)
                                        {
                                            heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min((((_10896 + (((_10854 * uint(float(_10769))) * _10854) * _10864)) + (_10864 * _10898)) + ((_10864 * _10900) * _10854)), 134217727u)] = 8.9683101716788292539118693330555e-44f.xxxx;
                                        }
                                    }
                                    uint _11191 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                                    bool _11193 = (_11191 >> 31u) != 0u;
                                    uint _11197 = min((_11193 ? 606783u : _11191), 999999u);
                                    float _11205 = _10753 + _567;
                                    uint _11206 = asuint(_11205);
                                    uint _13042;
                                    uint _13051;
                                    uint _13060;
                                    uint _13069;
                                    uint _13078;
                                    uint _13087;
                                    uint _13096;
                                    uint _13105;
                                    uint _13114;
                                    uint _13123;
                                    uint _13132;
                                    uint _13141;
                                    uint _13150;
                                    uint _13159;
                                    uint _13168;
                                    bool _13640;
                                    if ((32.0f > _207) ? (!(asfloat(heap_ByteAddressBuffer(_11197).Load<uint>((min(((_11193 ? (_11191 << 4u) : 0u) + 160u), 2147483584u) >> 2u) * 4 + 0)) >= _11205)) : true)
                                    {
                                        _13042 = _208;
                                        _13051 = _4954;
                                        _13060 = _4955;
                                        _13069 = _4956;
                                        _13078 = _4957;
                                        _13087 = _4958;
                                        _13096 = _4959;
                                        _13105 = _4960;
                                        _13114 = _4961;
                                        _13123 = _4962;
                                        _13132 = _11206;
                                        _13141 = _7830;
                                        _13150 = _10691;
                                        _13159 = _10692;
                                        _13168 = _4964;
                                        _13640 = _13638;
                                    }
                                    else
                                    {
                                        uint _11216 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                        uint _11217 = min(_11216, 999999u);
                                        uint _11226 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11216, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                        uint _11227 = 1200u + _11226;
                                        uint _11235 = 1204u + _11226;
                                        uint _11243 = 1208u + _11226;
                                        uint _11251 = 1212u + _11226;
                                        float _11258 = asfloat(heap_ByteAddressBuffer(_11217).Load<uint>((min(((_11251 < _11226) ? 1212u : _11251), 2147483584u) >> 2u) * 4 + 0));
                                        uint _11259 = 1292u + _11226;
                                        uint _11268 = asuint(mad(_11258, _10754, asfloat(heap_ByteAddressBuffer(_11217).Load<uint>((min(((_11227 < _11226) ? 1200u : _11227), 2147483584u) >> 2u) * 4 + 0))));
                                        uint _11272 = asuint(mad(_11258, _10755, asfloat(heap_ByteAddressBuffer(_11217).Load<uint>((min(((_11235 < _11226) ? 1204u : _11235), 2147483584u) >> 2u) * 4 + 0))));
                                        uint _11275;
                                        uint _11277;
                                        _11275 = 0u;
                                        _11277 = asuint(mad(asfloat(heap_ByteAddressBuffer(_11217).Load<uint>((min(((_11259 < _11226) ? 1292u : _11259), 2147483584u) >> 2u) * 4 + 0)), _10756, asfloat(heap_ByteAddressBuffer(_11217).Load<uint>((min(((_11243 < _11226) ? 1208u : _11243), 2147483584u) >> 2u) * 4 + 0))));
                                        bool _12944;
                                        bool _13639;
                                        uint _11273 = 0u;
                                        uint _11279 = _11272;
                                        uint _11281 = _11268;
                                        float _11283;
                                        float _11286;
                                        float _11289;
                                        uint _11294;
                                        bool _11297;
                                        for (;;)
                                        {
                                            _11283 = asfloat(_11281);
                                            bool _11285 = abs(_11283) > 1.0f;
                                            _11286 = asfloat(_11279);
                                            bool _11288 = abs(_11286) > 1.0f;
                                            _11289 = asfloat(_11277);
                                            bool _11291 = abs(_11289) > 1.0f;
                                            _11294 = (_11285 || (_11288 || _11291)) ? 4294967295u : 0u;
                                            _11297 = _11285 ? false : (_11288 ? false : (!_11291));
                                            uint _11325;
                                            if (_11297)
                                            {
                                                _11325 = 0u;
                                            }
                                            else
                                            {
                                                uint _11302 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                                uint _11303 = min(_11302, 999999u);
                                                uint _11312 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11302, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _11313 = 1836u + _11312;
                                                _11325 = ((asuint(asfloat(heap_ByteAddressBuffer(_11303).Load<uint>((min(((_11313 < _11312) ? 1836u : _11313), 2147483584u) >> 2u) * 4 + 0))) + 4294967295u) > _11275) ? 4294967295u : 0u;
                                            }
                                            if (4294967295u == _11325)
                                            {
                                                uint _11276 = _11275 + 1u;
                                                uint _11686 = _11276 << 4u;
                                                uint _11687 = _11686 + 1200u;
                                                uint _11688 = _11686 + 1292u;
                                                uint _11693 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                                uint _11694 = min(_11693, 999999u);
                                                uint _11703 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11693, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _11704 = _11687 + _11703;
                                                uint _11712 = _11687 + 4u;
                                                uint _11713 = _11712 + _11703;
                                                uint _11721 = _11687 + 8u;
                                                uint _11722 = _11721 + _11703;
                                                uint _11730 = _11687 + 12u;
                                                uint _11731 = _11730 + _11703;
                                                float _11738 = asfloat(heap_ByteAddressBuffer(_11694).Load<uint>((min(((_11731 < _11703) ? _11730 : _11731), 2147483584u) >> 2u) * 4 + 0));
                                                uint _11739 = _11688 + _11703;
                                                uint _11274 = _11273 + 1u;
                                                if (_11274 < 4096u)
                                                {
                                                    _11273 = _11274;
                                                    _11275 = _11276;
                                                    _11277 = asuint(mad(asfloat(heap_ByteAddressBuffer(_11694).Load<uint>((min(((_11739 < _11703) ? _11688 : _11739), 2147483584u) >> 2u) * 4 + 0)), _10756, asfloat(heap_ByteAddressBuffer(_11694).Load<uint>((min(((_11722 < _11703) ? _11721 : _11722), 2147483584u) >> 2u) * 4 + 0))));
                                                    _11279 = asuint(mad(_11738, _10755, asfloat(heap_ByteAddressBuffer(_11694).Load<uint>((min(((_11713 < _11703) ? _11712 : _11713), 2147483584u) >> 2u) * 4 + 0))));
                                                    _11281 = asuint(mad(_11738, _10754, asfloat(heap_ByteAddressBuffer(_11694).Load<uint>((min(((_11704 < _11703) ? _11687 : _11704), 2147483584u) >> 2u) * 4 + 0))));
                                                    continue;
                                                }
                                                else
                                                {
                                                    _13639 = true;
                                                    _12944 = false;
                                                    break;
                                                }
                                            }
                                            else
                                            {
                                                _13639 = false;
                                                _12944 = true;
                                                break;
                                            }
                                        }
                                        uint _13041;
                                        uint _13050;
                                        uint _13059;
                                        uint _13068;
                                        uint _13077;
                                        uint _13086;
                                        uint _13095;
                                        uint _13104;
                                        uint _13113;
                                        uint _13122;
                                        uint _13131;
                                        uint _13140;
                                        uint _13149;
                                        uint _13158;
                                        uint _13167;
                                        if (_12944)
                                        {
                                            uint _13040;
                                            uint _13049;
                                            uint _13058;
                                            uint _13067;
                                            uint _13076;
                                            uint _13085;
                                            uint _13094;
                                            uint _13103;
                                            uint _13112;
                                            uint _13121;
                                            uint _13130;
                                            uint _13139;
                                            uint _13148;
                                            uint _13157;
                                            uint _13166;
                                            if (4294967295u == _11294)
                                            {
                                                _13040 = _11277;
                                                _13049 = _4954;
                                                _13058 = _4955;
                                                _13067 = _4956;
                                                _13076 = _4957;
                                                _13085 = _4958;
                                                _13094 = _4959;
                                                _13103 = _4960;
                                                _13112 = _4961;
                                                _13121 = _4962;
                                                _13130 = _11206;
                                                _13139 = _7830;
                                                _13148 = _10691;
                                                _13157 = _10692;
                                                _13166 = _4964;
                                            }
                                            else
                                            {
                                                uint _11332 = asuint(asfloat(table_lists.Load<uint>((_640 >> 2u) * 4 + 0)));
                                                uint _11333 = min(_11332, 999999u);
                                                uint _11342 = asuint(asfloat(view_shifts.Load<uint>((min((min(_11332, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _11343 = 1032u + _11342;
                                                uint _11351 = asuint(asfloat(heap_ByteAddressBuffer(_11333).Load<uint>((min(((_11343 < _11342) ? 1032u : _11343), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _11352 = 1036u + _11342;
                                                uint _11361 = asuint(asfloat(heap_ByteAddressBuffer(_11333).Load<uint>((min(((_11352 < _11342) ? 1036u : _11352), 2147483584u) >> 2u) * 4 + 0)));
                                                uint _11367 = min((((_113 + 3776u) >> 5u) << 2u), 2147483584u);
                                                uint _11372 = asuint(asfloat(table_lists.Load<uint>((_931 >> 2u) * 4 + 0)));
                                                bool _11374 = (_11372 >> 31u) != 0u;
                                                uint _11378 = min((_11374 ? 606783u : _11372), 999999u);
                                                float2 _11387 = asfloat(uint2(_592, heap_ByteAddressBuffer(_11378).Load<uint>(((min(((_11374 ? (_11372 << 4u) : 0u) + 112u), 2147483584u) >> 2u) + 1u) * 4 + 0)));
                                                float _11388 = _11387.y;
                                                float _11389 = mad(_11289, 0.5f, 0.5f);
                                                float _11390 = mad(_11286, 0.5f, 0.5f);
                                                uint _11391 = uint(float(_11275));
                                                float _11392 = float(_11361);
                                                float _11393 = float(_11351);
                                                float _11395 = _11392 * _11389;
                                                float _11399 = ((_11392 == 0.0f) || (_11389 == 0.0f)) ? 0.0f : _11395;
                                                float _11401 = _11393 * _11390;
                                                bool _11402 = _11393 == 0.0f;
                                                float _11405 = (_11402 || (_11390 == 0.0f)) ? 0.0f : _11401;
                                                float _11406 = mad(_11283, 0.5f, 0.5f);
                                                uint _11407 = uint(int(mad(_11392, _11389, -0.5f)));
                                                uint _11408 = uint(int(mad(_11393, _11390, -0.5f)));
                                                float _11410 = _11393 * _11406;
                                                float _11413 = (_11402 || (_11406 == 0.0f)) ? 0.0f : _11410;
                                                uint _11414 = uint(int(mad(_11393, _11406, -0.5f)));
                                                uint _11618;
                                                uint _11415 = 0u;
                                                uint _11417 = 0u;
                                                bool _11420;
                                                uint _11421;
                                                bool _11422;
                                                bool _11423;
                                                bool _11425;
                                                for (;;)
                                                {
                                                    _11420 = _11351 <= _11408;
                                                    _11421 = (_11417 >> 2u) + _11414;
                                                    _11422 = _11361 <= _11407;
                                                    _11423 = _11351 <= _11421;
                                                    _11425 = _11420 || (_11422 || _11423);
                                                    if (!_11425)
                                                    {
                                                        if (int(4294967295u) < int((_11407 | _11421) | _11408))
                                                        {
                                                            float _11430 = 0.5f - _11405;
                                                            float _11432 = 0.5f - _11413;
                                                            float _11433 = _11430 + float(int(_11408));
                                                            float _11435 = _11432 + float(int(_11421));
                                                            float _11436 = 0.5f - _11399;
                                                            float _11437 = _11433 * _11433;
                                                            bool _11438 = _11433 == 0.0f;
                                                            float _11440 = _11436 + float(int(_11407));
                                                            float _11443 = rsqrt(mad(_11440, _11440, mad(_11435, _11435, _11438 ? 0.0f : _11437)));
                                                            float _11444 = _11443 * _11433;
                                                            bool _11445 = _11443 == 0.0f;
                                                            float _11447 = (_11445 || _11438) ? 0.0f : _11444;
                                                            float _11448 = _11443 * _11435;
                                                            float _11452 = (-0.0f) - _474;
                                                            float _11453 = _11452 * _11447;
                                                            float _11458 = _11443 * _11440;
                                                            float _11462 = (-0.0f) - _463;
                                                            float _11464 = (-0.0f) - _479;
                                                            if (0.0f < clamp(mad((_11445 || (_11440 == 0.0f)) ? 0.0f : _11458, _11464, mad(_11462, (_11445 || (_11435 == 0.0f)) ? 0.0f : _11448, ((_11452 == 0.0f) || (_11447 == 0.0f)) ? 0.0f : _11453)), 0.0f, 1.0f))
                                                            {
                                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_11367 >> 2u) * 4 + 0))), 999999u))[min((((_11407 + (((_11351 * _11391) * _11351) * _11361)) + (_11361 * _11408)) + ((_11361 * _11421) * _11351)), 134217727u)] = _11388.xxxx;
                                                            }
                                                        }
                                                    }
                                                    uint _11487 = 1u + _11407;
                                                    bool _11488 = _11361 <= _11487;
                                                    if (!(_11420 || (_11423 || _11488)))
                                                    {
                                                        if (int(4294967295u) < int((_11487 | _11421) | _11408))
                                                        {
                                                            float _11495 = 0.5f - _11405;
                                                            float _11497 = 0.5f - _11413;
                                                            float _11498 = _11495 + float(int(_11408));
                                                            float _11500 = _11497 + float(int(_11421));
                                                            float _11501 = 0.5f - _11399;
                                                            float _11502 = _11498 * _11498;
                                                            bool _11503 = _11498 == 0.0f;
                                                            float _11505 = _11501 + float(int(_11487));
                                                            float _11508 = rsqrt(mad(_11505, _11505, mad(_11500, _11500, _11503 ? 0.0f : _11502)));
                                                            float _11509 = _11508 * _11498;
                                                            bool _11510 = _11508 == 0.0f;
                                                            float _11512 = (_11510 || _11503) ? 0.0f : _11509;
                                                            float _11513 = _11508 * _11500;
                                                            float _11517 = _11508 * _11505;
                                                            float _11521 = (-0.0f) - _474;
                                                            float _11522 = _11521 * _11512;
                                                            float _11527 = (-0.0f) - _463;
                                                            float _11529 = (-0.0f) - _479;
                                                            if (0.0f < clamp(mad((_11510 || (_11505 == 0.0f)) ? 0.0f : _11517, _11529, mad(_11527, (_11510 || (_11500 == 0.0f)) ? 0.0f : _11513, ((_11521 == 0.0f) || (_11512 == 0.0f)) ? 0.0f : _11522)), 0.0f, 1.0f))
                                                            {
                                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_11367 >> 2u) * 4 + 0))), 999999u))[min((((_11487 + (((_11351 * _11391) * _11351) * _11361)) + (_11361 * _11408)) + ((_11361 * _11421) * _11351)), 134217727u)] = _11388.xxxx;
                                                            }
                                                        }
                                                    }
                                                    uint _11552 = 1u + _11408;
                                                    bool _11554 = _11351 <= _11552;
                                                    if (!(_11422 || (_11423 || _11554)))
                                                    {
                                                        if (int(4294967295u) < int((_11407 | _11421) | _11552))
                                                        {
                                                            float _11561 = 0.5f - _11405;
                                                            float _11563 = 0.5f - _11413;
                                                            float _11564 = _11561 + float(int(_11552));
                                                            float _11566 = _11563 + float(int(_11421));
                                                            float _11567 = 0.5f - _11399;
                                                            float _11568 = _11564 * _11564;
                                                            bool _11569 = _11564 == 0.0f;
                                                            float _11571 = _11567 + float(int(_11407));
                                                            float _11574 = rsqrt(mad(_11571, _11571, mad(_11566, _11566, _11569 ? 0.0f : _11568)));
                                                            float _11575 = _11574 * _11564;
                                                            bool _11576 = _11574 == 0.0f;
                                                            float _11578 = (_11576 || _11569) ? 0.0f : _11575;
                                                            float _11579 = _11574 * _11566;
                                                            float _11583 = _11574 * _11571;
                                                            float _11587 = (-0.0f) - _474;
                                                            float _11588 = _11587 * _11578;
                                                            float _11593 = (-0.0f) - _463;
                                                            float _11595 = (-0.0f) - _479;
                                                            if (0.0f < clamp(mad((_11576 || (_11571 == 0.0f)) ? 0.0f : _11583, _11595, mad(_11593, (_11576 || (_11566 == 0.0f)) ? 0.0f : _11579, ((_11587 == 0.0f) || (_11578 == 0.0f)) ? 0.0f : _11588)), 0.0f, 1.0f))
                                                            {
                                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_11367 >> 2u) * 4 + 0))), 999999u))[min((((_11407 + (((_11351 * _11391) * _11351) * _11361)) + (_11361 * _11552)) + ((_11361 * _11421) * _11351)), 134217727u)] = _11388.xxxx;
                                                            }
                                                        }
                                                    }
                                                    _11618 = (_11417 + 1u) + 1u;
                                                    if (!(_11423 || (_11488 || _11554)))
                                                    {
                                                        if (int(4294967295u) < int((_11487 | _11421) | _11552))
                                                        {
                                                            float _11625 = 0.5f - _11405;
                                                            float _11627 = 0.5f - _11413;
                                                            float _11628 = _11625 + float(int(_11552));
                                                            float _11630 = _11627 + float(int(_11421));
                                                            float _11631 = 0.5f - _11399;
                                                            float _11632 = _11628 * _11628;
                                                            bool _11633 = _11628 == 0.0f;
                                                            float _11635 = _11631 + float(int(_11487));
                                                            float _11638 = rsqrt(mad(_11635, _11635, mad(_11630, _11630, _11633 ? 0.0f : _11632)));
                                                            float _11639 = _11638 * _11628;
                                                            bool _11640 = _11638 == 0.0f;
                                                            float _11642 = (_11640 || _11633) ? 0.0f : _11639;
                                                            float _11643 = _11638 * _11630;
                                                            float _11647 = _11638 * _11635;
                                                            float _11651 = (-0.0f) - _474;
                                                            float _11652 = _11651 * _11642;
                                                            float _11657 = (-0.0f) - _463;
                                                            float _11659 = (-0.0f) - _479;
                                                            if (0.0f < clamp(mad((_11640 || (_11635 == 0.0f)) ? 0.0f : _11647, _11659, mad(_11657, (_11640 || (_11630 == 0.0f)) ? 0.0f : _11643, ((_11651 == 0.0f) || (_11642 == 0.0f)) ? 0.0f : _11652)), 0.0f, 1.0f))
                                                            {
                                                                heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((_11367 >> 2u) * 4 + 0))), 999999u))[min((((_11487 + (((_11351 * _11391) * _11351) * _11361)) + (_11361 * _11552)) + ((_11361 * _11421) * _11351)), 134217727u)] = _11388.xxxx;
                                                            }
                                                        }
                                                    }
                                                    uint _11418 = (_11618 + 1u) + 1u;
                                                    uint _11416 = _11415 + 1u;
                                                    if ((_11418 == 8u) || (_11416 >= 4096u))
                                                    {
                                                        break;
                                                    }
                                                    else
                                                    {
                                                        _11415 = _11416;
                                                        _11417 = _11418;
                                                        continue;
                                                    }
                                                }
                                                _13040 = _11407;
                                                _13049 = _4954;
                                                _13058 = _4955;
                                                _13067 = _4956;
                                                _13076 = _4957;
                                                _13085 = _4958;
                                                _13094 = _4959;
                                                _13103 = _4960;
                                                _13112 = _4961;
                                                _13121 = _4962;
                                                _13130 = _11206;
                                                _13139 = _7830;
                                                _13148 = _10691;
                                                _13157 = _10692;
                                                _13166 = _4964;
                                            }
                                            _13041 = _13040;
                                            _13050 = _13049;
                                            _13059 = _13058;
                                            _13068 = _13067;
                                            _13077 = _13076;
                                            _13086 = _13085;
                                            _13095 = _13094;
                                            _13104 = _13103;
                                            _13113 = _13112;
                                            _13122 = _13121;
                                            _13131 = _13130;
                                            _13140 = _13139;
                                            _13149 = _13148;
                                            _13158 = _13157;
                                            _13167 = _13166;
                                        }
                                        else
                                        {
                                            _13041 = _592;
                                            _13050 = _592;
                                            _13059 = _592;
                                            _13068 = _592;
                                            _13077 = _592;
                                            _13086 = _592;
                                            _13095 = _592;
                                            _13104 = _592;
                                            _13113 = _592;
                                            _13122 = _592;
                                            _13131 = _592;
                                            _13140 = _592;
                                            _13149 = _592;
                                            _13158 = _592;
                                            _13167 = _592;
                                        }
                                        _13042 = _13041;
                                        _13051 = _13050;
                                        _13060 = _13059;
                                        _13069 = _13068;
                                        _13078 = _13077;
                                        _13087 = _13086;
                                        _13096 = _13095;
                                        _13105 = _13104;
                                        _13114 = _13113;
                                        _13123 = _13122;
                                        _13132 = _13131;
                                        _13141 = _13140;
                                        _13150 = _13149;
                                        _13159 = _13158;
                                        _13168 = _13167;
                                        _13640 = _13639;
                                    }
                                    _13043 = _13042;
                                    _13052 = _13051;
                                    _13061 = _13060;
                                    _13070 = _13069;
                                    _13079 = _13078;
                                    _13088 = _13087;
                                    _13097 = _13096;
                                    _13106 = _13105;
                                    _13115 = _13114;
                                    _13124 = _13123;
                                    _13133 = _13132;
                                    _13142 = _13141;
                                    _13151 = _13150;
                                    _13160 = _13159;
                                    _13169 = _13168;
                                    _13641 = _13640;
                                }
                                else
                                {
                                    _13043 = _592;
                                    _13052 = _592;
                                    _13061 = _592;
                                    _13070 = _592;
                                    _13079 = _592;
                                    _13088 = _592;
                                    _13097 = _592;
                                    _13106 = _592;
                                    _13115 = _592;
                                    _13124 = _592;
                                    _13133 = _592;
                                    _13142 = _592;
                                    _13151 = _592;
                                    _13160 = _592;
                                    _13169 = _592;
                                    _13641 = _13638;
                                }
                                _13044 = _13043;
                                _13053 = _13052;
                                _13062 = _13061;
                                _13071 = _13070;
                                _13080 = _13079;
                                _13089 = _13088;
                                _13098 = _13097;
                                _13107 = _13106;
                                _13116 = _13115;
                                _13125 = _13124;
                                _13134 = _13133;
                                _13143 = _13142;
                                _13152 = _13151;
                                _13161 = _13160;
                                _13170 = _13169;
                                _13642 = _13641;
                            }
                            else
                            {
                                _13044 = _208;
                                _13053 = _4954;
                                _13062 = _4955;
                                _13071 = _4956;
                                _13080 = _4957;
                                _13089 = _4958;
                                _13098 = _4959;
                                _13107 = _4960;
                                _13116 = _4961;
                                _13125 = _4962;
                                _13134 = _4963;
                                _13143 = _7830;
                                _13152 = _10691;
                                _13161 = _10692;
                                _13170 = 0u;
                                _13642 = _13637;
                            }
                            _13045 = _13044;
                            _13054 = _13053;
                            _13063 = _13062;
                            _13072 = _13071;
                            _13081 = _13080;
                            _13090 = _13089;
                            _13099 = _13098;
                            _13108 = _13107;
                            _13117 = _13116;
                            _13126 = _13125;
                            _13135 = _13134;
                            _13144 = _13143;
                            _13153 = _13152;
                            _13162 = _13161;
                            _13171 = _13170;
                            _13643 = _13642;
                        }
                        else
                        {
                            _13045 = _592;
                            _13054 = _592;
                            _13063 = _592;
                            _13072 = _592;
                            _13081 = _592;
                            _13090 = _592;
                            _13099 = _592;
                            _13108 = _592;
                            _13117 = _592;
                            _13126 = _592;
                            _13135 = _592;
                            _13144 = _592;
                            _13153 = _592;
                            _13162 = _592;
                            _13171 = _592;
                            _13643 = _13637;
                        }
                        _13046 = _13045;
                        _13055 = _13054;
                        _13064 = _13063;
                        _13073 = _13072;
                        _13082 = _13081;
                        _13091 = _13090;
                        _13100 = _13099;
                        _13109 = _13108;
                        _13118 = _13117;
                        _13127 = _13126;
                        _13136 = _13135;
                        _13145 = _13144;
                        _13154 = _13153;
                        _13163 = _13162;
                        _13172 = _13171;
                        _13644 = _13643;
                    }
                    else
                    {
                        _13046 = _592;
                        _13055 = _592;
                        _13064 = _592;
                        _13073 = _592;
                        _13082 = _592;
                        _13091 = _592;
                        _13100 = _592;
                        _13109 = _592;
                        _13118 = _592;
                        _13127 = _592;
                        _13136 = _592;
                        _13145 = _592;
                        _13154 = _592;
                        _13163 = _592;
                        _13172 = _592;
                        _13644 = _13632;
                    }
                    _13047 = _13046;
                    _13056 = _13055;
                    _13065 = _13064;
                    _13074 = _13073;
                    _13083 = _13082;
                    _13092 = _13091;
                    _13101 = _13100;
                    _13110 = _13109;
                    _13119 = _13118;
                    _13128 = _13127;
                    _13137 = _13136;
                    _13146 = _13145;
                    _13155 = _13154;
                    _13164 = _13163;
                    _13173 = _13172;
                    _13645 = _13644;
                }
                else
                {
                    _13047 = _592;
                    _13056 = _592;
                    _13065 = _592;
                    _13074 = _592;
                    _13083 = _592;
                    _13092 = _592;
                    _13101 = _592;
                    _13110 = _592;
                    _13119 = _592;
                    _13128 = _592;
                    _13137 = _592;
                    _13146 = _592;
                    _13155 = _592;
                    _13164 = _592;
                    _13173 = _592;
                    _13645 = _13627;
                }
                _13048 = _13047;
                _13057 = _13056;
                _13066 = _13065;
                _13075 = _13074;
                _13084 = _13083;
                _13093 = _13092;
                _13102 = _13101;
                _13111 = _13110;
                _13120 = _13119;
                _13129 = _13128;
                _13138 = _13137;
                _13147 = _13146;
                _13156 = _13155;
                _13165 = _13164;
                _13174 = _13173;
                _12896 = _13645;
            }
            else
            {
                _13048 = _592;
                _13057 = _592;
                _13066 = _592;
                _13075 = _592;
                _13084 = _592;
                _13093 = _592;
                _13102 = _592;
                _13111 = _592;
                _13120 = _592;
                _13129 = _592;
                _13138 = _592;
                _13147 = _592;
                _13156 = _592;
                _13165 = _592;
                _13174 = _592;
                _12896 = _13620;
            }
            if (_12896)
            {
                return;
            }
            _11882 = _13048;
            _11883 = _13057;
            _11884 = _13066;
            _11885 = _13075;
            _11886 = _13084;
            _11887 = _13093;
            _11888 = _13102;
            _11889 = _13111;
            _11890 = _13120;
            _11891 = _13129;
            _11892 = _13138;
            _11893 = _13147;
            _11894 = _13156;
            _11895 = _13165;
            _11896 = _13174;
        }
        uint _11906 = _11892 & 2147483647u;
        uint _11907 = _11906 - 939524096u;
        uint _11913 = ((_11907 + 4095u) + ((_11907 >> 13u) & 1u)) >> 13u;
        uint _11919 = _11906 >> 23u;
        uint _11920 = 126u - _11919;
        uint _11923 = (_11920 > 31u) ? 31u : _11920;
        uint _11928 = (_11919 == 0u) ? 0u : ((_11906 & 8388607u) | 8388608u);
        uint _11929 = _11928 >> _11923;
        uint _11930 = _11923 - 1u;
        float _11956 = asfloat(_11888);
        float _11957 = 2047.0f * _11956;
        float _11961 = asfloat(_11891);
        float _11962 = 2047.0f * _11961;
        uint _11981 = min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
        uint _12017 = (_182 << 1u) + _182;
        heap_RWBuffer_float4(_11981)[min(_12017, 134217727u)] = asfloat((((_11884 << 27u) | ((0u != _11893) ? 32768u : 0u)) | (uint((_11956 == 0.0f) ? 0.0f : _11957) << 16u)) | (32767u & ((_11882 & 4294901760u) | ((((_11906 > 2139095040u) ? (((_11906 >> 13u) & 1023u) | 32256u) : ((_11906 < 947912704u) ? (_11929 + (((_11928 >> _11930) & 1u) & (uint((_11928 & ((1u << _11930) - 1u)) != 0u) | (_11929 & 1u)))) : ((_11906 == 2139095040u) ? 31744u : ((_11913 >= 31744u) ? 31744u : _11913)))) | ((_11892 >> 16u) & 32768u)) & 65535u)))).xxxx;
        heap_RWBuffer_float4(_11981)[min((1u + _12017), 134217727u)] = asfloat(((130048u & (_11886 << 10u)) | (_11887 << 17u)) | (1023u & _11885)).xxxx;
        heap_RWBuffer_float4(_11981)[min((2u + _12017), 134217727u)] = asfloat((((((0u != _11895) ? 268435456u : 0u) | ((0u != _11890) ? 1073741824u : 0u)) | ((0u != _11896) ? 2147483648u : 0u)) | uint((_11961 == 0.0f) ? 0.0f : _11962)) | (268433408u & (_11889 << 11u))).xxxx;
        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 384u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[_183] = asfloat(_11883).xxxx;
        _12035 = _11894;
    }
    else
    {
        _12035 = 65535u;
    }
    bool _12036 = 65535u != _12035;
    if (_12036)
    {
        heap_RWBuffer_float4(min(asuint(asfloat(table_lists.Load<uint>((min((((_81 + 320u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min(((_144 << 7u) + _143), 134217727u)] = asfloat(_12035).xxxx;
    }
    uint _12058 = min((((_81 + 256u) >> 5u) << 2u), 2147483584u);
    uint _12062;
    uint _12059 = 0u;
    uint _12061 = 1u;
    bool _12063;
    for (;;)
    {
        _12063 = 0u != _12061;
        if (_12063)
        {
            uint _12064 = WaveReadLaneFirst(_12035);
            bool _12065 = _12064 == _12035;
            if (!(_12036 ? (!_12065) : true))
            {
                bool _12068 = _12036 && _12065;
                uint _12070 = WaveActiveSum(uint(_12068));
                if (firstbitlow(WaveActiveBallot(_12068).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))
                {
                    uint _12082 = _12064 * 4u;
                    uint _12087 = asuint(asfloat(table_lists.Load<uint>((_12058 >> 2u) * 4 + 0)));
                    uint _12095 = asuint(asfloat(view_shifts.Load<uint>((min((min(_12087, 2097151u) << 2u), 2147483584u) >> 2u) * 4 + 0)));
                    uint _12096 = _12082 + _12095;
                    uint _12104;
                    heap_RWByteAddressBuffer(min(_12087, 999999u)).InterlockedAdd((min(((_12096 < _12095) ? _12082 : _12096), 2147483584u) >> 2u) * 4 + 0, _12070, _12104);
                }
            }
            _12062 = 1u ^ uint(_12065);
        }
        else
        {
            _12062 = 0u;
        }
        uint _12060 = _12059 + 1u;
        if ((countbits(WaveActiveBallot(0u != _12062).x) != 0u) && (_12060 < 4096u))
        {
            _12059 = _12060;
            _12061 = _12062;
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
