// a1b20bc47e3c9597, compute: CS_RTDistantShadowTrace32_Tiled_d6296256_Wrapped, the distant shadow of
// the directional light (pass_rt_dirshadow_dispatch), one wave of 32 lanes per group of 8 x 4 pixels.
//
// From VODKA v0.7.7 (github.com/skuza-oss/vodka, GPL-3.0-or-later). Modified for vodka-rdna on 2026-12-18: what only
// a committed triangle hit has is read behind the test for one (apps/larp/src/guarded.rs).
//
// The layer's translation of the console program (its DXIL decompiled), with its
// bindings restored as the translation makes them (README "Bindings": heap views through
// ResourceDescriptorHeap typed as the translation's handles, at the slots the translation reads
// from the table lists, t252 space1, an index the translation marks non-uniform kept so; user data
// b0 space0 16 dwords, [WaveSize(32)] [numthreads(32, 1, 1)]) and these changes, each marked where
// it is:
// - the four walks of the console's ray-tracing structure (sites 1 to 4: console E 0x908, 0x19A0,
//   0x2D18, 0x3DB0) and the root load before each (header +48) are host ray queries of structure
//   view 0 (t248, sites 1 and 3) and view 1 (t249, sites 2 and 4) (a1b20bc47e3c9597.compute.views);
// - each walk's candidate body, the alpha test of a non-opaque shadow caster, is the query's
//   Proceed loop body (candidate_commits), with the candidate's fields from the query;
// - after sites 1 and 3, the reads of the committed hit's instance +52, instance +60 and triangle
//   +48 take the query's committed fields;
// - each candidate loop stops where its walk stops: the walk counts its passes per lane and ends a
//   lane with nothing committed when !(0xFFFF > count), a literal (site 1 v26 0x1644, site 2 v26
//   0x26D4, site 3 v27 0x3A54, site 4 v27 0x4AE4); the loop counts its candidates and stops (Abort)
//   at the same test. No X reads the count (each path from it writes the register before any read),
//   so a capped lane is a miss to the code after.
//   A pass of the console's walk is a node visit and a pass of the candidate loop is a candidate,
//   and a ray has at most as many candidates as node visits: so the host's stop never ends a ray
//   the console would not have ended, and it may let one go on that the console would have ended.
// - the title memory by address (t254, u253), which only these read, and the walks' group-shared
//   stack are not declared.
// The rest is the translation as it came: every name is a number of the decompile.

static bool _16615;
static uint _16702;

struct BindlessCBV_1_1_1
{
    float4 _m0[4096];
};

ByteAddressBuffer _39 : register(t252, space1);
// The host top levels of the two structure views (a1b20bc47e3c9597.compute.views).
RaytracingAccelerationStructure sceneP : register(t248, space1); // table slot 1 +0x60: sites 1 and 3
RaytracingAccelerationStructure sceneQ : register(t249, space1); // table slot 1 +0x20: sites 2 and 4
Texture2D<float4> heap_tex2d_nu(uint i) { Texture2D<float4> r = ResourceDescriptorHeap[NonUniformResourceIndex(i)]; return r; }

// A table's constant view, by its dword of the table's list (t252): with the top bit set its constants lie in
// the heap view (the raw view of the title's graphics heap as the card reads it in place, at the view heap
// slot after the null slot that ends the title's slots) at the offset in its low 28 bits times 16; otherwise
// the dword is the slot of a raw view that begins at them. Row `row` of them (16 bytes).
static const uint HEAP_VIEW_SLOT = 606783u;
float4 table_cbv(uint e, uint row)
{
    bool placed = (e >> 31u) != 0u;
    ByteAddressBuffer b = ResourceDescriptorHeap[min(placed ? HEAP_VIEW_SLOT : e, 999999u)];
    return asfloat(b.Load4((placed ? (e << 4u) : 0u) + (row << 4u)));
}
RWBuffer<float4> heap_rwbuf(uint i) { RWBuffer<float4> r = ResourceDescriptorHeap[i]; return r; }
RWTexture2D<float4> heap_rwtex2d(uint i) { RWTexture2D<float4> r = ResourceDescriptorHeap[i]; return r; }
// The bytes (0, 4, 8 or 12) by which the raw view at each host view heap slot begins before the
// console's view (larp_shader::emit::SLOT_SHIFTS, t253 space1): added to every byte offset through a
// view from the heap, except where the sum passes 2^32, as the translation does.
ByteAddressBuffer view_shifts : register(t253, space1);
uint shifted(uint slot, uint off) { uint s = view_shifts.Load<uint>(min(slot, 2097151u) * 4); uint b = off + s; return b < s ? off : b; }
ByteAddressBuffer heap_srv_raw(uint i) { ByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
Texture2D<float4> heap_tex2d(uint i) { Texture2D<float4> r = ResourceDescriptorHeap[i]; return r; }
RWByteAddressBuffer heap_uav_raw(uint i) { RWByteAddressBuffer r = ResourceDescriptorHeap[i]; return r; }
RWByteAddressBuffer heap_uav_raw_nu(uint i) { RWByteAddressBuffer r = ResourceDescriptorHeap[NonUniformResourceIndex(i)]; return r; }

cbuffer _50_52 : register(b0, space0)
{
    float4 _52_m0[4] : packoffset(c0);
};

SamplerState _55 : register(s0, space0);
SamplerState _56 : register(s1, space0);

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

// The candidate body of the four sites (console C..J: 0x1318..0x1524, 0x23B0..0x25BC,
// 0x3728..0x3934, 0x47C0..0x49CC), the alpha test of a non-opaque shadow caster. The four are one
// code (register-normalised; the translation's four, line for line); this is site 1's
// as the translation has it, names kept, and true where it commits (decision register -1, J).
// Its inputs from the query, where the walk read the structure:
// - _3595, the candidate t: CandidateTriangleRayT;
// - _3656, instance +52: CandidateInstanceContributionToHitGroupIndex (bits 0-23 of the word,
//   whose flags byte the body masks off with & 0x3FFF);
// - _3759, triangle +48 >> 8: CandidateGeometryIndex. The body adds it where the candidate's
//   instance pointer (s92) and triangle pointer (v29) are not 0, which a candidate's always are;
// - _3838, instance +48 (InstanceID | mask << 24): CandidateInstanceID. The body reads bits
//   10-22 and 0-9 of it, none of the mask's.
// The tests the walk made before C (t >= t min, t < t max, the face's cull) hold for every
// candidate a query gives, so their terms (_3598, _3599, _3601) are true here.
// Uniformity: on the console the wave walks the top level together, so every lane in the body
// sits in the same instance, and the body takes the per-material and UV-matrix indices from the
// first lane (v_readfirstlane, 0x1474, 0x14A8) and the texture's descriptor by a scalar load
// (0x14E0). Lanes in a query's loop can each have a candidate of their own: each takes its own
// values, which are the console's, and the texture is
// indexed non-uniformly.
bool candidate_commits(float _3595, uint _3656, uint _3759, uint _3838, float3 rq_origin, float3 rq_direction,
                       uint _968, uint _973, uint _978)
{
    // (direction s18 s22 s62 and origin v12 v17 v18 are the translation's _932 _927 _939 and
    // _1090 _1100 _1098: s18, s22 and s62 are dwords 2, 6 and 10 of the constant buffer, 0x454-0x45C)
    float _932 = rq_direction.x;
    float _927 = rq_direction.y;
    float _939 = rq_direction.z;
    float _1090 = rq_origin.x;
    float _1100 = rq_origin.y;
    float _1098 = rq_origin.z;
    // The record r of R (s4 +0x100, 116 bytes each): instance +52 & 0x3FFF plus the geometry index.
    uint _3760 = _3759 + (16383u & asuint(asfloat(_3656)));
    uint _3761 = _3760 * 116u;
    // The views at bytes 32, 256 and 672 of the table at root parameter 0 (_968, _973, _978 are
    // their byte offsets in the table lists, t252), read from the lists where the translation does.
    uint _3769 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
    bool _3778 = 0u == (32u & asuint(asfloat(heap_srv_raw(_3769).Load<uint>(shifted(_3769, (min((_3761 + 4u), 2147483584u) >> 2u) * 4 + 0)))));
    uint _3798;
    if (_3778)
    {
        uint _3784 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
        _3798 = (3u == (7u & asuint(asfloat(heap_srv_raw(_3784).Load<uint>(shifted(_3784, (min(_3761, 2147483584u) >> 2u) * 4 + 0)))))) ? 4294967295u : 0u;
    }
    else
    {
        _3798 = _3760;
    }
    uint _4072;
    if (_3778)
    {
        _4072 = _3798;
    }
    else
    {
        // The alpha test at the world hit position origin + t · direction.
        float _3800 = _927 * _3595;
        float _3801 = _3800 + _1100;
        float _3802 = _939 * _3595;
        float _3803 = _3802 + _1098;
        uint _3847 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
        float _3860 = _932 * _3595;
        float _3861 = _3860 + _1090;
        // (console: v_readfirstlane, 0x1474; the lane's own value)
        uint _3862 = ((_3838 >> 10u) & 8191u) * 68u;
        // (console: v_readfirstlane, 0x14A8; the lane's own value)
        uint _3870 = min(asuint(asfloat(_39.Load<uint>((_968 >> 2u) * 4 + 0))), 999999u);
        uint _3887 = ((asuint(asfloat(heap_srv_raw(_3870).Load<uint>(shifted(_3870, (min((_3862 + 60u), 2147483584u) >> 2u) * 4 + 0)))) >> 16u) + (1023u & _3838)) << 5u;
        uint _3893 = min(asuint(asfloat(_39.Load<uint>((_978 >> 2u) * 4 + 0))), 999999u);
        float _3942 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 4u), 2147483584u) >> 2u) * 4 + 0))) * _3801;
        float _3943 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 20u), 2147483584u) >> 2u) * 4 + 0))) * _3801;
        float _3944 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 8u), 2147483584u) >> 2u) * 4 + 0))) * _3803;
        float _3945 = _3944 + asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 12u), 2147483584u) >> 2u) * 4 + 0)));
        float _3946 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min(_3887, 2147483584u) >> 2u) * 4 + 0))) * _3861;
        float _3947 = _3946 + _3942;
        float _3949 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 16u), 2147483584u) >> 2u) * 4 + 0))) * _3861;
        float _3950 = _3949 + _3943;
        float _3951 = asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 24u), 2147483584u) >> 2u) * 4 + 0))) * _3803;
        float _3952 = _3951 + asfloat(heap_srv_raw(_3893).Load<uint>(shifted(_3893, (min((_3887 + 28u), 2147483584u) >> 2u) * 4 + 0)));
        float _3957 = _3947 + _3945;
        float _3958 = _3950 + _3952;
        // (console: the descriptor by s_load_dwordx8, 0x14E0; indexed per lane here)
        float4 _3962 = heap_tex2d_nu(min(min(((asuint(asfloat(heap_srv_raw(_3870).Load<uint>(shifted(_3870, (min((_3862 + 48u), 2147483584u) >> 2u) * 4 + 0)))) << 5u) >> 5u), 606782u), 999999u)).SampleLevel(_55, float2(_3957, _3958), 0.0f);
        uint _3965 = asuint(_3962.x);
        uint _3969 = _3965 & 2147483647u;
        uint _3970 = _3969 - 939524096u;
        uint _3976 = ((_3970 + 4095u) + ((_3970 >> 13u) & 1u)) >> 13u;
        uint _3982 = _3969 >> 23u;
        uint _3984 = 126u - _3982;
        uint _3987 = (_3984 > 31u) ? 31u : _3984;
        uint _3993 = (_3982 == 0u) ? 0u : ((_3969 & 8388607u) | 8388608u);
        uint _3994 = _3993 >> _3987;
        uint _3995 = _3987 - 1u;
        uint _4018 = asuint(_3962.y);
        uint _4021 = _4018 & 2147483647u;
        uint _4022 = _4021 - 939524096u;
        uint _4027 = ((_4022 + 4095u) + ((_4022 >> 13u) & 1u)) >> 13u;
        uint _4032 = _4021 >> 23u;
        uint _4033 = 126u - _4032;
        uint _4035 = (_4033 > 31u) ? 31u : _4033;
        uint _4039 = (_4032 == 0u) ? 0u : ((_4021 & 8388607u) | 8388608u);
        uint _4040 = _4039 >> _4035;
        uint _4041 = _4035 - 1u;
        uint _4064 = (((((_3969 > 2139095040u) ? (((_3969 >> 13u) & 1023u) | 32256u) : ((_3969 < 947912704u) ? (_3994 + (((_3993 >> _3995) & 1u) & (uint((_3993 & ((1u << _3995) - 1u)) != 0u) | (_3994 & 1u)))) : ((_3969 == 2139095040u) ? 31744u : ((_3976 >= 31744u) ? 31744u : _3976)))) | ((_3965 >> 16u) & 32768u)) | ((((_4021 > 2139095040u) ? (((_4021 >> 13u) & 1023u) | 32256u) : ((_4021 < 947912704u) ? (_4040 + (((_4039 >> _4041) & 1u) & (uint((_4039 & ((1u << _4041) - 1u)) != 0u) | (_4040 & 1u)))) : ((_4021 == 2139095040u) ? 31744u : ((_4027 >= 31744u) ? 31744u : _4027)))) | ((_4018 >> 16u) & 32768u)) << 16u)) >> 16u) & 65535u;
        // Commit where the sample's channel 1 (as f16) reaches the record's threshold (R +84).
        _4072 = (spvUnpackHalf2x16(_4064).x >= asfloat(heap_srv_raw(_3847).Load<uint>(shifted(_3847, (min(((_3798 * 116u) + 84u), 2147483584u) >> 2u) * 4 + 0)))) ? 4294967295u : 0u;
    }
    return 4294967295u == _4072;
}

void comp_main()
{
    uint4 _73 = asuint(_52_m0[1u]);
    uint _75 = gl_WorkGroupID.x + _73.w;
    uint _78 = WaveReadLaneFirst(gl_LocalInvocationIndex);
    uint _84 = (_78 & 4294967264u) + WaveGetLaneIndex();
    uint _89 = _73.y;
    uint _97 = min((((_89 + 128u) >> 5u) << 2u), 2147483584u);
    uint _119 = _73.x;
    uint4 _122 = asuint(_52_m0[2u]);
    uint _123 = _122.x;
    uint _124 = _122.y;
    uint _125 = _122.z;
    uint _126 = _122.w;
    uint4 _129 = asuint(_52_m0[3u]);
    uint _130 = _129.x;
    uint _203;
    uint _204;
    uint _205;
    if (firstbitlow(WaveActiveBallot(true).x) == countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u)))
    {
        uint _175 = min(asuint(asfloat(_39.Load<uint>((min((((_89 + 64u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
        uint _192 = WaveReadLaneFirst(asuint(heap_rwbuf(min(asuint(asfloat(_39.Load<uint>((min((((_119 + 1920u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u))[min((asuint(asfloat(heap_srv_raw(_175).Load<uint>(shifted(_175, (min(((asuint(table_cbv(asuint(asfloat(_39.Load<uint>((min((((_89 + 352u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 0u)).x & 31u) << 3u), 2147483584u) >> 2u) * 4 + 0)))) + (_75 >> 1u)), 134217727u)].xxxx.x));
        _203 = (_192 >> 16u) & 65535u;
        _204 = ((_192 >> 8u) & 255u) << 4u;
        _205 = (_192 & 255u) << 4u;
    }
    else
    {
        _203 = 0u;
        _204 = 0u;
        _205 = 0u;
    }
    uint _211 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
    uint _213 = min(68u, 2147483584u);
    uint _219 = min(72u, 2147483584u);
    uint _225 = min(76u, 2147483584u);
    float _230 = asfloat(heap_srv_raw(_211).Load<uint>(shifted(_211, (_225 >> 2u) * 4 + 0)));
    uint _231 = min(80u, 2147483584u);
    float _236 = asfloat(heap_srv_raw(_211).Load<uint>(shifted(_211, (_231 >> 2u) * 4 + 0)));
    uint _237 = WaveReadLaneFirst(_205);
    uint _238 = WaveReadLaneFirst(_204);
    uint _239 = WaveReadLaneFirst(_203);
    uint _240 = _237 + ((_84 % 8u) << 1u);
    uint _241 = _238 + ((((_84 / 8u) % 4u) << 1u) + ((_75 << 3u) & 8u));
    bool _244 = asfloat(heap_srv_raw(_211).Load<uint>(shifted(_211, (_213 >> 2u) * 4 + 0))) > float(_240);
    bool _245 = asfloat(heap_srv_raw(_211).Load<uint>(shifted(_211, (_219 >> 2u) * 4 + 0))) > float(_241);
    if (!(_244 ? (!_245) : true))
    {
        uint _248 = _241 >> 1u;
        uint _251 = _240 >> 1u;
        uint _252 = _248 << 1u;
        uint _253 = _251 << 1u;
        uint _258 = min((((_119 + 2240u) >> 5u) << 2u), 2147483584u);
        uint _272 = ((_241 >> 3u) + (_240 >> 3u)) + asuint(table_cbv(asuint(asfloat(_39.Load<uint>((_258 >> 2u) * 4 + 0))), 13u)).w;
        uint _273 = 1u + _272;
        uint _274 = 1u & _272;
        uint _276 = _274 | _253;
        uint _278 = ((_273 >> 1u) & 1u) | _252;
        float _281 = 0.5f + float(_276);
        float _283 = 0.5f + float(_278);
        float _284 = _230 * _281;
        uint _285 = asuint(_284);
        float _286 = _236 * _283;
        uint _287 = asuint(_286);
        if (!((0.0f > _284) || ((1.0f <= _284) || ((0.0f > _286) || (1.0f <= _286)))))
        {
            uint _301 = min((((_119 + 320u) >> 5u) << 2u), 2147483584u);
            uint _307 = min(asuint(asfloat(_39.Load<uint>((_301 >> 2u) * 4 + 0))), 999999u);
            uint _313 = min((((_89 + 224u) >> 5u) << 2u), 2147483584u);
            uint _319 = min(asuint(asfloat(_39.Load<uint>((_313 >> 2u) * 4 + 0))), 999999u);
            uint _323 = 1u | _253;
            uint _324 = 1u | _252;
            uint _329 = (_273 & 2u) | _274;
            bool _330 = (_239 & 6u) == 6u;
            uint _331 = min(1520u, 2147483584u);
            float4 _338 = heap_tex2d(_319).Load(int3(uint2(_253, _252), 0u));
            float _341 = _338.x;
            uint _342 = asuint(_341);
            float4 _343 = heap_tex2d(_319).Load(int3(uint2(_323, _252), 0u));
            float _345 = _343.x;
            uint _346 = asuint(_345);
            float4 _347 = heap_tex2d(_319).Load(int3(uint2(_253, _324), 0u));
            float _349 = _347.x;
            uint _350 = asuint(_349);
            float4 _351 = heap_tex2d(_319).Load(int3(uint2(_323, _324), 0u));
            float _353 = _351.x;
            uint _354 = asuint(_353);
            bool _357 = 1u == (1u & (asuint(asfloat(heap_srv_raw(_307).Load<uint>(shifted(_307, (_331 >> 2u) * 4 + 0)))) ^ (_248 ^ _251)));
            uint _360 = (_244 && (_245 && _357)) ? 4286578687u : 2139095039u;
            uint _366 = (_244 && (_245 && (0.0f == _341))) ? _360 : _342;
            uint _370 = (_244 && (_245 && (0.0f == _345))) ? _360 : _346;
            float _371 = asfloat(_370);
            float _372 = asfloat(_366);
            bool _373 = _371 > _372;
            bool _378 = _357 ? (!_373) : true;
            bool _380 = _357 ? false : (_371 < _372);
            uint _384 = _378 ? (_380 ? _370 : _366) : _370;
            uint _388 = (_244 && (_245 && (0.0f == _349))) ? _360 : _350;
            float _389 = asfloat(_388);
            float _390 = asfloat(_384);
            bool _391 = _389 > _390;
            bool _395 = _357 ? false : (_389 < _390);
            uint _400 = (_357 ? (!_391) : true) ? (_395 ? _388 : _384) : _388;
            uint _404 = (_244 && (_245 && (0.0f == _353))) ? _360 : _354;
            float _405 = asfloat(_404);
            float _406 = asfloat(_400);
            bool _407 = _405 > _406;
            bool _411 = _357 ? false : (_405 < _406);
            uint _412 = _411 ? 3u : ((_357 && _407) ? 3u : (_395 ? 2u : ((_357 && _391) ? 2u : (_380 ? 1u : (_378 ? 0u : ((_357 && _373) ? 1u : _273))))));
            uint _472;
            uint _473;
            uint _474;
            uint _475;
            uint _476;
            if (_329 != _412)
            {
                float _421 = 1.0f / abs(asfloat((_357 ? (!_407) : true) ? (_411 ? _404 : _400) : _404));
                float _435 = (-0.0f) - abs(asfloat((_244 && (_245 && (3u == _329))) ? _354 : ((_244 && (_245 && (2u == _329))) ? _350 : ((_244 && (_245 && (1u == _329))) ? _346 : _342))));
                float _437 = _435 * _421;
                float _438 = _437 + 1.0f;
                bool _440 = !(0.02500000037252902984619140625f > abs(_438));
                uint _446 = _440 ? ((_412 & 1u) | _253) : _276;
                uint _448 = _440 ? ((_440 ? (_412 >> 1u) : _278) | _252) : _278;
                float _456 = 0.5f + asfloat(_440 ? asuint(float(_446)) : _287);
                float _460 = 0.5f + asfloat(_440 ? asuint(float(_448)) : _285);
                float _464 = _230 * asfloat(_440 ? asuint(_456) : _287);
                float _468 = _236 * asfloat(_440 ? asuint(_460) : _329);
                _472 = _448;
                _473 = _446;
                _474 = _440 ? asuint(_468) : _287;
                _475 = _440 ? asuint(_464) : _285;
                _476 = _440 ? _412 : _329;
            }
            else
            {
                _472 = _278;
                _473 = _276;
                _474 = _287;
                _475 = _285;
                _476 = _329;
            }
            uint _496 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
            uint _498 = min(8u, 2147483584u);
            uint _503 = min(12u, 2147483584u);
            uint _509 = min(16u, 2147483584u);
            uint _514 = min(20u, 2147483584u);
            uint _520 = min(24u, 2147483584u);
            uint _526 = min(28u, 2147483584u);
            uint _532 = min(32u, 2147483584u);
            uint _537 = min(36u, 2147483584u);
            uint _544 = min(40u, 2147483584u);
            uint _550 = min(44u, 2147483584u);
            uint _556 = min(48u, 2147483584u);
            float _567 = asfloat(_474) * (-2.0f);
            float _569 = _567 + 1.0f;
            uint _571 = (_239 >> 2u) & 1u;
            float4 _575 = heap_tex2d(min(asuint(asfloat(_39.Load<uint>((min((((_119 + 1664u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_473, _472), 0u));
            uint _584 = min((((_119 + 800u) >> 5u) << 2u), 2147483584u);
            uint _597 = min((((_89 + 384u) >> 5u) << 2u), 2147483584u);
            uint _603 = asuint(asfloat(_39.Load<uint>((_597 >> 2u) * 4 + 0)));
            uint4 _607 = asuint(table_cbv(_603, 0u));
            uint _608 = _607.x;
            uint _609 = _607.y;
            uint _610 = _607.z;
            uint4 _613 = asuint(table_cbv(_603, 1u));
            uint _614 = _613.x;
            uint _615 = _613.y;
            uint _616 = _613.z;
            uint4 _619 = asuint(table_cbv(_603, 2u));
            uint _620 = _619.x;
            uint _621 = _619.y;
            uint _622 = _619.z;
            float _623 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_514 >> 2u) * 4 + 0))) * _569;
            float _624 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_532 >> 2u) * 4 + 0))) * _569;
            float _625 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_550 >> 2u) * 4 + 0))) * _569;
            uint _629 = asuint(heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_584 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_473, _472), 0u)).y);
            float _630 = 255.0f * _575.y;
            float _632 = 255.0f * _575.z;
            float _633 = 255.0f * _575.w;
            uint _638 = (uint(_632) << 8u) | uint(_630);
            float _644 = asfloat(_475) * 2.0f;
            float _646 = _644 + (-1.0f);
            uint _651 = 7u & _629;
            float _653 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_509 >> 2u) * 4 + 0))) * _646;
            float _654 = _653 + _623;
            float _655 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_526 >> 2u) * 4 + 0))) * _646;
            float _656 = _655 + _624;
            float _658 = 0.00024420025874860584735870361328125f * float(4095u & _638);
            float _661 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_544 >> 2u) * 4 + 0))) * _646;
            float _662 = _661 + _625;
            float _663 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_520 >> 2u) * 4 + 0))) + _654;
            float _664 = 0.00024420025874860584735870361328125f * float((((uint(_633) << 16u) | _638) >> 12u) & 4095u);
            float _665 = _658 * 2.0f;
            float _666 = _665 + (-1.0f);
            float _667 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_537 >> 2u) * 4 + 0))) + _656;
            float _668 = _664 * 2.0f;
            float _669 = _668 + (-1.0f);
            float _671 = 1.0f - abs(_666);
            float _673 = _671 - abs(_669);
            float _678 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_503 >> 2u) * 4 + 0))) + 1.0f;
            float _679 = (-0.0f) - _673;
            float _686 = clamp(((asuint(_679) & 2147483647u) == 0u) ? _679 : max(_679, _679), 0.0f, 1.0f);
            float _687 = asfloat((_244 && (_245 && (3u == _476))) ? _354 : ((_244 && (_245 && (2u == _476))) ? _350 : ((_244 && (_245 && (1u == _476))) ? _346 : _342)));
            float _688 = _678 - _687;
            float _691 = (-0.0f) - _686;
            float _694 = 1.0f / _688;
            float _695 = _669 + ((_244 && (_245 && (0.0f <= _669))) ? _691 : _686);
            uint _699 = 3u & _629;
            float _700 = _695 * _695;
            float _701 = _666 + ((_244 && (_245 && (0.0f <= _666))) ? _691 : _686);
            float _704 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_498 >> 2u) * 4 + 0))) * _694;
            float _705 = _701 * _701;
            float _706 = _705 + _700;
            float _708 = _673 * _673;
            float _709 = _708 + _706;
            float _711 = rsqrt(_709);
            float _716 = (-0.0f) - _704;
            float _717 = (_244 && (_245 && ((2u == _651) || ((1u == _699) || (1u == (1u & (_629 >> 6u))))))) ? _716 : _704;
            uint _718 = asuint(_717);
            float _719 = asfloat(heap_srv_raw(_496).Load<uint>(shifted(_496, (_556 >> 2u) * 4 + 0))) + _662;
            float _720 = abs(_717);
            float _721 = _663 * _720;
            float _722 = _721 + 0.0f;
            float _723 = _667 * _720;
            float _724 = _723 + 0.0f;
            float _725 = _719 * _720;
            float _726 = _725 + 0.0f;
            float _727 = _701 * _711;
            uint _728 = asuint(_727);
            float _729 = _695 * _711;
            uint _730 = asuint(_729);
            float _732 = _673 * _711;
            uint _733 = asuint(_732);
            uint _873;
            if (_330)
            {
                float _735 = asfloat(_608) * _722;
                float _737 = asfloat(_609) * _722;
                float _739 = asfloat(_614) * _724;
                float _740 = _739 + _735;
                float _742 = asfloat(_615) * _724;
                float _743 = _742 + _737;
                float _745 = asfloat(_620) * _726;
                float _746 = _745 + _740;
                float _748 = asfloat(_621) * _726;
                float _749 = _748 + _743;
                uint _755 = asuint(asfloat(_39.Load<uint>((_597 >> 2u) * 4 + 0)));
                uint4 _760 = asuint(table_cbv(_755, 9u));
                uint4 _766 = asuint(table_cbv(_755, 10u));
                uint4 _772 = asuint(table_cbv(_755, 11u));
                uint4 _778 = asuint(table_cbv(_755, 15u));
                uint4 _784 = asuint(table_cbv(_755, 14u));
                uint4 _789 = asuint(table_cbv(_755, 13u));
                float _794 = asfloat(_772.x) * _746;
                float _795 = _794 + asfloat(_778.x);
                float _798 = asfloat(_766.x) * _746;
                float _799 = _798 + asfloat(_784.x);
                float _802 = asfloat(_760.x) * _746;
                float _803 = _802 + asfloat(_789.x);
                float _806 = asfloat(_772.y) * _749;
                float _807 = _806 + asfloat(_778.y);
                float _810 = asfloat(_760.y) * _749;
                float _811 = _810 + asfloat(_789.y);
                float _814 = asfloat(_766.y) * _749;
                float _815 = _814 + asfloat(_784.y);
                float _816 = abs(_795);
                float _817 = abs(_807);
                uint _819 = asuint(_816);
                uint _820 = asuint(_817);
                float _826 = (((_819 | _820) & 2147483647u) == 0u) ? asfloat(_819 & _820) : max(_816, _817);
                float _828 = abs(_803);
                float _829 = abs(_811);
                uint _831 = asuint(_828);
                uint _832 = asuint(_829);
                float _838 = (((_831 | _832) & 2147483647u) == 0u) ? asfloat(_831 & _832) : max(_828, _829);
                float _840 = abs(_799);
                float _841 = abs(_815);
                uint _843 = asuint(_840);
                uint _844 = asuint(_841);
                float _850 = (((_843 | _844) & 2147483647u) == 0u) ? asfloat(_843 & _844) : max(_840, _841);
                uint _853 = asuint(_838) | asuint(_850);
                float _857 = ((_853 & 2147483647u) == 0u) ? asfloat(_853) : min(_838, _850);
                uint _860 = asuint(_857) | asuint(_826);
                float _865 = (((_860 & 2147483647u) == 0u) ? asfloat(_860) : min(_857, _826)) * 16.666667938232421875f;
                float _867 = _865 + (-7.0f);
                _873 = uint(_244 && (_245 && ((-1.0f) < _867)));
            }
            else
            {
                _873 = _571;
            }
            uint _878 = min((((_119 + 960u) >> 5u) << 2u), 2147483584u);
            bool _900 = 1u < (4294967293u + _651);
            float _901 = asfloat(asuint(table_cbv(asuint(asfloat(_39.Load<uint>((_258 >> 2u) * 4 + 0))), 13u)).x);
            float _902 = asfloat(2147483647u & _718);
            float _903 = _901 * _902;
            float _904 = 8.0f * _903;
            uint _906 = asuint(_904);
            float _916 = 0.5f * ((((953267991u | _906) & 2147483647u) == 0u) ? asfloat(953267991u & _906) : max(9.9999997473787516355514526367188e-05f, _904));
            float _920 = 255.0f * heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_878 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_473, _472), 0u)).w;
            bool _923 = 5u == (31u & uint(_920));
            bool _924 = 1u != _699;
            bool _926 = _900 && (_923 && _924);
            float _927 = asfloat(_616);
            float _928 = (-0.0f) - _927;
            float _929 = _928 * _729;
            uint _930 = asuint(_929);
            float _932 = asfloat(_610);
            float _933 = (-0.0f) - _932;
            float _935 = _933 * _727;
            float _936 = _935 + asfloat(_926 ? _930 : _730);
            float _939 = asfloat(_622);
            float _940 = (-0.0f) - _939;
            float _942 = _940 * _732;
            float _943 = _942 + asfloat(_926 ? asuint(_936) : _730);
            bool _952 = _244 && (_245 && (_900 && (_923 && (_924 && (0.0f > asfloat(_926 ? asuint(_943) : _730))))));
            float _953 = (-0.0f) - _727;
            float _957 = (-0.0f) - _729;
            float _961 = (-0.0f) - _732;
            uint _968 = min((((_119 + 32u) >> 5u) << 2u), 2147483584u);
            uint _973 = min((((_119 + 256u) >> 5u) << 2u), 2147483584u);
            uint _978 = min((((_119 + 672u) >> 5u) << 2u), 2147483584u);
            bool _979 = 0u != _873;
            uint _7785;
            uint _7786;
            bool _16602;
            bool _16935;
            if (_330 ? false : (!_979))
            {
                _7785 = 1065353216u;
                _7786 = 1u;
                _16935 = false;
                _16602 = true;
            }
            else
            {
                float _982 = asfloat(_926 ? asuint(_952 ? _957 : _729) : _730);
                float _983 = _927 * _982;
                uint _984 = _124 & 65535u;
                float _985 = (-140.0f) + _902;
                uint _995 = uint((uint64_t(_123) | (uint64_t(_984) << 32ull)) >> 8ull);
                float _996 = asfloat(_926 ? asuint(_952 ? _953 : _727) : _728);
                float _997 = _932 * _996;
                float _998 = _997 + _983;
                float _999 = 0.01666666753590106964111328125f * _985;
                float _1001 = clamp(_999, 0.0f, 1.0f);
                uint64_t _1003 = uint64_t(_995) << 8ull;
                float _1007 = asfloat(_926 ? asuint(_952 ? _961 : _732) : _733);
                float _1008 = _939 * _1007;
                float _1009 = _1008 + _998;
                uint _1010 = uint(_1003) | 48u;
                // The root load (header +48) is the constant 1: the root test's skip is gone, and an empty
                // top level gives a miss through the query.
                uint _1050 = 1u;
                float _1051 = (-2.0f) * _1001;
                float _1052 = _1051 + 3.0f;
                float _1054 = abs(_1009);
                uint _1057 = asuint(_1054);
                float _1065 = 0.5f * _916;
                float _1066 = _916 * _1007;
                uint _1067 = asuint(_1066);
                float _1068 = _1001 * _1052;
                float _1069 = 1.0f / ((((1036831949u | _1057) & 2147483647u) == 0u) ? asfloat(1036831949u & _1057) : max(0.100000001490116119384765625f, _1054));
                float _1070 = _916 * _982;
                float _1072 = _916 * _996;
                float _1073 = _1001 * _1068;
                float _1074 = 0.5f * _1066;
                float _1075 = _1074 + _726;
                float _1076 = 0.5f * _1072;
                float _1077 = _1076 + _722;
                float _1078 = 0.5f * _1070;
                float _1079 = _1078 + _724;
                float _1080 = _1073 * (-5.0f);
                float _1082 = _1080 + 8.5f;
                float _1084 = 0.20000000298023223876953125f * _1069;
                float _1086 = _1084 + _1065;
                bool _1087 = int(_1050) > int(0u);
                float _1088 = 4096.0f * _933;
                float _1090 = _1088 + _1077;
                uint _1096 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u));
                float _1097 = 4096.0f * _940;
                float _1098 = _1097 + _1075;
                float _1099 = 4096.0f * _928;
                float _1100 = _1099 + _1079;
                float _1101 = _1086 + _1082;
                bool _1105 = _244 && (_245 && (_330 ? _1087 : (_979 && _1087)));
                uint4 _1106 = WaveActiveBallot(_1105);
                uint _1107 = _1106.x;
                bool _1108 = !_1087;
                uint site1_contribution = 0u;
                uint site1_geometry = 0u;
                uint _4297;
                uint _4298;
                bool _16604;
                bool _16929;
                if (_330 ? _1108 : (_979 ? _1108 : true))
                {
                    _4297 = 0u;
                    _4298 = 0u;
                    _16929 = false;
                    _16604 = true;
                }
                else
                {
                    // Site 1 (console E 0x908, X 0x1720) as a host ray query of structure view 0 (t248, table
                    // slot 1 +0x60). The ray as the node tests take it: origin v12 v17 v18, direction v14 v15 v16
                    // (s18 s22 s62: the constant buffer's dwords 2, 6 and 10, 0x454-0x45C; here _932 _927 _939,
                    // and the origin v12 = v20 - 4096 s18, v17 = v34 - 4096 s22, v18 -= 4096 s62 (0x878-0x89C) is
                    // _1090 _1100 _1098), t min v22 (the triangle test's t >= v22, 0x12C0), t max v27 = 4096 - v22
                    // (t < v27, 0x12C8). A lane traces where t min < t max and no component of the ray is NaN
                    // (the walk takes t min <= t < t max, so an empty interval takes nothing). Mask 0xA0
                    // (instance +48 & 0xA0000000, 0xB5C). Back faces culled (cull multiplier 1, 0xFCC). Accept-first: an opaque candidate or a body commit ends the lane's
                    // walk (action 0, 0x12F8, 0x1528). Opacity as D3D12 decides it, from the geometry's flag and
                    // the instance's (the opaque test reads triangle +48 bit 0 and instance flags & 12).
                    // Outputs at X: v24 (triangle) and v25 (instance) committed ? 1 : 0; the committed hit's
                    // instance +52 and triangle +48 >> 8 for the record reads after X (site1_contribution,
                    // site1_geometry); v27 (t) is dead after X.
                    float rq_tmin = _1065;
                    float rq_tmax = 4096.0f - _1065;
                    float3 rq_origin = float3(_1090, _1100, _1098);
                    float3 rq_direction = float3(_932, _927, _939);
                    bool rq_hit = false;
                    float rq_t = 0.0f;
                    uint rq_contribution = 0u;
                    uint rq_geometry = 0u;
                    if ((rq_tmin < rq_tmax) && !any(isnan(rq_origin)) && !any(isnan(rq_direction)))
                    {
                        uint rq_count = 0u;
                        RayQuery<RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> rq;
                        RayDesc rq_ray = { rq_origin, rq_tmin, rq_direction, rq_tmax };
                        rq.TraceRayInline(sceneP, RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 0xA0u, rq_ray);
                        while (rq.Proceed())
                        {
                            // The walk's stop: it counts its passes (v26) and ends the lane with nothing committed when
                            // !(0xFFFF > count) (0x1644); this loop counts its candidates and stops at the same test.
                            rq_count += 1u;
                            if (!(65535u > rq_count))
                            {
                                rq.Abort();
                                break;
                            }
                            // A non-opaque candidate: the body (C..J) decides; its commit ends the walk.
                            if ((rq.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE) && candidate_commits(rq.CandidateTriangleRayT(),
                                rq.CandidateInstanceContributionToHitGroupIndex(), rq.CandidateGeometryIndex(), rq.CandidateInstanceID(),
                                rq_origin, rq_direction, _968, _973, _978))
                            {
                                rq.CommitNonOpaqueTriangleHit();
                                break;
                            }
                        }
                        rq_hit = rq.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                        rq_t = rq.CommittedRayT();
                        rq_contribution = 0u;
                        rq_geometry = 0u;
                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                        [branch] if (rq_hit)
                        {
                            rq_contribution = rq.CommittedInstanceContributionToHitGroupIndex();
                            rq_geometry = rq.CommittedGeometryIndex();
                        }
                    }
                    _4297 = rq_hit ? 1u : 0u;
                    _4298 = rq_hit ? 1u : 0u;
                    site1_contribution = rq_contribution;
                    site1_geometry = rq_geometry;
                    _16929 = false;
                    _16604 = true;
                }
                uint _16823;
                uint _16826;
                bool _16934;
                bool _16950;
                if (_16604)
                {
                    uint _4538;
                    uint _4539;
                    if (0u != _4297)
                    {
                        uint64_t _4304 = uint64_t(_4298 >> 3u) << 6ull;
                        uint _4305 = uint(_4304);
                        uint _4308 = _4305 + (_123 & 4294967040u);
                        bool _4313 = 0u != _4298;
                        uint _4314 = 52u | _4308;
                        uint _4317 = ((((_984 & 255u) + uint(_4304 >> 32ull)) + uint(_4308 < _4305)) & 255u) << 16u;
                        // instance +52 of the committed hit (its contribution, bits 0-23; only & 0x3FFF is used)
                        uint _4349 = site1_contribution;
                        uint _4445;
                        if (_4313 ? false : true)
                        {
                            _4445 = 0u;
                        }
                        else
                        {
                            uint _4353 = 60u | _4308;
                            // instance +60, a base for triangle +48's address only: no value
                            uint _4387 = 0u;
                            uint64_t _4391 = uint64_t(_4297 >> 3u) << 6ull;
                            uint64_t _4396 = uint64_t(asuint(asfloat(_4387))) << 8ull;
                            uint _4397 = uint(_4396);
                            uint _4400 = _4397 + uint(_4391);
                            uint _4406 = 48u | _4400;
                            // triangle +48 >> 8 of the committed hit: its geometry index
                            _4445 = site1_geometry;
                        }
                        uint _4452 = min(asuint(asfloat(_39.Load<uint>((_301 >> 2u) * 4 + 0))), 999999u);
                        uint _4462 = (16383u & (_4445 + asuint(asfloat(_4349)))) * 116u;
                        uint _4469 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
                        uint _4535;
                        if (asuint(asfloat(heap_srv_raw(_4452).Load<uint>(shifted(_4452, (min(1808u, 2147483584u) >> 2u) * 4 + 0)))) == asuint(asfloat(heap_srv_raw(_4469).Load<uint>(shifted(_4469, (min((_4462 + 8u), 2147483584u) >> 2u) * 4 + 0)))))
                        {
                            uint _4485 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
                            uint _4492 = asuint(asfloat(heap_srv_raw(_4485).Load<uint>(shifted(_4485, (min((_4462 + 88u), 2147483584u) >> 2u) * 4 + 0))));
                            uint _4495 = _4492 >> 9u;
                            uint _4496 = _4492 >> 18u;
                            float _4511 = exp2(float(int((_4492 >> 27u) - 24u)));
                            float _4517 = float(510u & _4495) * _4511;
                            float _4518 = float(510u & _4492) * _4511;
                            float _4519 = float(510u & _4496) * _4511;
                            float _4522 = asfloat((1u == (1u & _4495)) ? 3212836864u : 1065353216u) * _4517;
                            float _4524 = asfloat((1u == (1u & _4492)) ? 3212836864u : 1065353216u) * _4518;
                            float _4526 = asfloat((1u == (1u & _4496)) ? 3212836864u : 1065353216u) * _4519;
                            float _4527 = _4522 * _4522;
                            float _4528 = _4524 * _4524;
                            float _4529 = _4528 + _4527;
                            float _4530 = _4526 * _4526;
                            float _4531 = _4530 + _4529;
                            _4535 = (sqrt(_4531) > _904) ? 4294967295u : 0u;
                        }
                        else
                        {
                            _4535 = 0u;
                        }
                        _4538 = uint(4294967295u == _4535);
                        _4539 = 4294967295u;
                    }
                    else
                    {
                        _4538 = 0u;
                        _4539 = 0u;
                    }
                    bool _4540 = 4294967295u == _4539;
                    uint _7742;
                    uint _7743;
                    uint _7744;
                    uint _7745;
                    uint _7746;
                    bool _16618;
                    bool _16933;
                    if (_4540)
                    {
                        _7742 = _610;
                        _7743 = 953267991u;
                        _7744 = 953267991u;
                        _7745 = 0u;
                        _7746 = 953267991u;
                        _16933 = _16929;
                        _16618 = true;
                    }
                    else
                    {
                        uint _4541 = _126 & 65535u;
                        uint _4547 = uint((uint64_t(_125) | (uint64_t(_4541) << 32ull)) >> 8ull);
                        float _4548 = 4096.0f - _1101;
                        uint _4549 = asuint(_4548);
                        uint64_t _4551 = uint64_t(_4547) << 8ull;
                        uint _4555 = uint(_4551) | 48u;
                        // The root load (header +48) is the constant 1: the root test's skip is gone, and an empty
                        // top level gives a miss through the query.
                        uint _4592 = 1u;
                        bool _4593 = int(_4592) > int(0u);
                        uint4 _4594 = WaveActiveBallot(_4593);
                        uint _4595 = _4594.x;
                        uint _7720;
                        uint _7721;
                        bool _16620;
                        bool _16932;
                        if (_4593)
                        {
                            // Site 2 (console E 0x19A0, X 0x27A8), on site 1's lanes without a hit, as a host ray query
                            // of structure view 1 (t249, table slot 1 +0x20). The ray: site 1's origin and direction,
                            // t min v20 (0x2358), t max v21 = 4096 - v20 (0x191C, 0x2360). Mask, culling, accept-first and
                            // opacity as site 1. Outputs at X: v25 (triangle) committed ? 1 : 0; v21 the committed t,
                            // else its value at E.
                            // Clamp the ray start to +0 but keep NaN for the ordered interval test.
                            float rq_tmin = (_1101 > 0.0f || isnan(_1101)) ? _1101 : 0.0f;
                            float rq_tmax = asfloat(_4549);
                            float3 rq_origin = float3(_1090, _1100, _1098);
                            float3 rq_direction = float3(_932, _927, _939);
                            bool rq_hit = false;
                            float rq_t = 0.0f;
                            uint rq_contribution = 0u;
                            uint rq_geometry = 0u;
                            if ((rq_tmin < rq_tmax) && !any(isnan(rq_origin)) && !any(isnan(rq_direction)))
                            {
                                uint rq_count = 0u;
                                RayQuery<RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> rq;
                                RayDesc rq_ray = { rq_origin, rq_tmin, rq_direction, rq_tmax };
                                rq.TraceRayInline(sceneQ, RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 0xA0u, rq_ray);
                                while (rq.Proceed())
                                {
                                    // The walk's stop: it counts its passes (v26) and ends the lane with nothing committed when
                                    // !(0xFFFF > count) (0x26D4); this loop counts its candidates and stops at the same test.
                                    rq_count += 1u;
                                    if (!(65535u > rq_count))
                                    {
                                        rq.Abort();
                                        break;
                                    }
                                    // A non-opaque candidate: the body (C..J) decides; its commit ends the walk.
                                    if ((rq.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE) && candidate_commits(rq.CandidateTriangleRayT(),
                                        rq.CandidateInstanceContributionToHitGroupIndex(), rq.CandidateGeometryIndex(), rq.CandidateInstanceID(),
                                        rq_origin, rq_direction, _968, _973, _978))
                                    {
                                        rq.CommitNonOpaqueTriangleHit();
                                        break;
                                    }
                                }
                                rq_hit = rq.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                rq_t = rq.CommittedRayT();
                                rq_contribution = 0u;
                                rq_geometry = 0u;
                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                [branch] if (rq_hit)
                                {
                                    rq_contribution = rq.CommittedInstanceContributionToHitGroupIndex();
                                    rq_geometry = rq.CommittedGeometryIndex();
                                }
                            }
                            _7720 = rq_hit ? asuint(rq_t) : _4549;
                            _7721 = rq_hit ? 1u : 0u;
                            _16932 = _16929;
                            _16620 = true;
                        }
                        else
                        {
                            _7720 = _4549;
                            _7721 = 0u;
                            _16932 = _16929;
                            _16620 = true;
                        }
                        uint _16827;
                        uint _16828;
                        uint _16829;
                        uint _16830;
                        uint _16831;
                        bool _16952;
                        if (_16620)
                        {
                            uint _7726 = (0u != _7721) ? ((4u > (4u & _7721)) ? 1u : 2u) : 0u;
                            bool _7727 = 0u != _7726;
                            float _7729 = asfloat(_7720);
                            float _7730 = _939 * _7729;
                            float _7731 = _7730 + _1098;
                            float _7733 = _927 * _7729;
                            float _7734 = _7733 + _1100;
                            float _7736 = _932 * _7729;
                            float _7737 = _7736 + _1090;
                            _16827 = _7726;
                            _16828 = _7727 ? asuint(_7731) : 953267991u;
                            _16829 = _7727 ? asuint(_7734) : 953267991u;
                            _16830 = uint(_7727);
                            _16831 = _7727 ? asuint(_7737) : 953267991u;
                            _16952 = true;
                        }
                        else
                        {
                            _16827 = _16702;
                            _16828 = _16702;
                            _16829 = _16702;
                            _16830 = _16702;
                            _16831 = _16702;
                            _16952 = false;
                        }
                        _7742 = _16827;
                        _7743 = _16828;
                        _7744 = _16829;
                        _7745 = _16830;
                        _7746 = _16831;
                        _16933 = _16932;
                        _16618 = _16952;
                    }
                    uint _16822;
                    uint _16825;
                    bool _16949;
                    if (_16618)
                    {
                        bool _7747 = 0u != _7745;
                        bool _7748 = !_4540;
                        uint _16821;
                        uint _16824;
                        if (_7747 ? false : _7748)
                        {
                            _16821 = 1065353216u;
                            _16824 = _4538;
                        }
                        else
                        {
                            bool _7751 = (0u == _7745) ? false : _7748;
                            bool _7753 = _7747 ? _7751 : (_4540 && _7751);
                            float _7754 = asfloat(_7744);
                            float _7755 = _7754 * _7754;
                            float _7758 = asfloat(_7746);
                            float _7760 = _7758 * _7758;
                            float _7761 = _7760 + asfloat(_7753 ? asuint(_7755) : _7742);
                            float _7764 = asfloat(_7743);
                            float _7766 = _7764 * _7764;
                            float _7767 = _7766 + asfloat(_7753 ? asuint(_7761) : _7742);
                            float _7775 = (-200.0f) + asfloat(_7753 ? asuint(sqrt(asfloat(_7753 ? asuint(_7767) : _7742))) : 0u);
                            float _7780 = (-0.01666666753590106964111328125f) * asfloat(_7753 ? asuint(_7775) : 0u);
                            _16821 = _7753 ? asuint(clamp(_7780, 0.0f, 1.0f)) : 0u;
                            _16824 = _4538;
                        }
                        _16822 = _16821;
                        _16825 = _16824;
                        _16949 = true;
                    }
                    else
                    {
                        _16822 = _16702;
                        _16825 = _16702;
                        _16949 = false;
                    }
                    _16823 = _16822;
                    _16826 = _16825;
                    _16934 = _16933;
                    _16950 = _16949;
                }
                else
                {
                    _16823 = _16702;
                    _16826 = _16702;
                    _16934 = _16929;
                    _16950 = false;
                }
                _7785 = _16823;
                _7786 = _16826;
                _16935 = _16934;
                _16602 = _16950;
            }
            bool _16600;
            if (_16602)
            {
                uint _7790 = min((((_89 + 320u) >> 5u) << 2u), 2147483584u);
                bool _7791 = 0.0f == _687;
                uint _7803;
                uint _7804;
                uint _7805;
                uint _7806;
                if (_7791)
                {
                    heap_rwtex2d(min(asuint(asfloat(_39.Load<uint>((_7790 >> 2u) * 4 + 0))), 999999u))[uint2(_251, _248)] = 0.0f.xxxx;
                    _7803 = 0u;
                    _7804 = 0u;
                    _7805 = 0u;
                    _7806 = 0u;
                }
                else
                {
                    _7803 = _253;
                    _7804 = _252;
                    _7805 = _472;
                    _7806 = _473;
                }
                bool _16947;
                if (_7791)
                {
                    _16947 = _16935;
                }
                else
                {
                    uint _7807 = WaveReadLaneFirst(_7785);
                    float _7809 = asfloat(_7785);
                    uint4 _7815 = WaveActiveBallot(_244 && (_245 && (!(asfloat(_7807) == _7809))));
                    uint _7840;
                    if (countbits(WaveActiveBallot(_244 && (_245 && (0u != _7786))).x) != 0u)
                    {
                        _7840 = 4294967295u;
                    }
                    else
                    {
                        _7840 = (asuint(table_cbv(asuint(asfloat(_39.Load<uint>((_258 >> 2u) * 4 + 0))), 13u)).y != 0u) ? 4294967295u : 0u;
                    }
                    bool _7852 = 4294967295u == _7840;
                    uint _7855 = uint(_244 && (_245 && _7852));
                    uint _14942;
                    uint _14943;
                    uint _14944;
                    uint _14945;
                    uint _14946;
                    uint _14947;
                    uint _14948;
                    bool _16628;
                    bool _16946;
                    if (_7852 ? false : ((asuint(table_cbv(asuint(asfloat(_39.Load<uint>((_258 >> 2u) * 4 + 0))), 14u)).y & 16u) == 0u))
                    {
                        _14942 = _7805;
                        _14943 = _7806;
                        _14944 = _474;
                        _14945 = _475;
                        _14946 = _718;
                        _14947 = _7785;
                        _14948 = _7855;
                        _16946 = _16935;
                        _16628 = true;
                    }
                    else
                    {
                        uint _16703;
                        uint _16705;
                        uint _16707;
                        uint _16709;
                        uint _16711;
                        uint _16713;
                        uint _16715;
                        bool _16945;
                        bool _16955;
                        if (((countbits(_7815.x) != 0u) ? 0u : 1u) == 0u)
                        {
                            uint _7876 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
                            uint _7930 = 1u ^ ((_7806 & 1u) | _7803);
                            uint _7931 = 1u ^ ((_7805 & 1u) | _7804);
                            uint _7944 = asuint(heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_584 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_7930, _7931), 0u)).y);
                            float _7946 = 0.5f + float(_7930);
                            float _7947 = 0.5f + float(_7931);
                            float _7951 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_503 >> 2u) * 4 + 0))) + 1.0f;
                            float _7952 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_231 >> 2u) * 4 + 0))) * _7947;
                            float _7954 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_225 >> 2u) * 4 + 0))) * _7946;
                            float _7956 = _7952 * (-2.0f);
                            float _7957 = _7956 + 1.0f;
                            float _7958 = _7954 * 2.0f;
                            float _7959 = _7958 + (-1.0f);
                            float _7960 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_514 >> 2u) * 4 + 0))) * _7957;
                            float _7961 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_532 >> 2u) * 4 + 0))) * _7957;
                            float _7962 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_550 >> 2u) * 4 + 0))) * _7957;
                            float _7963 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_509 >> 2u) * 4 + 0))) * _7959;
                            float _7964 = _7963 + _7960;
                            float _7965 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_526 >> 2u) * 4 + 0))) * _7959;
                            float _7966 = _7965 + _7961;
                            float _7967 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_544 >> 2u) * 4 + 0))) * _7959;
                            float _7968 = _7967 + _7962;
                            float _7969 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_520 >> 2u) * 4 + 0))) + _7964;
                            float _7970 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_537 >> 2u) * 4 + 0))) + _7966;
                            float _7971 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_556 >> 2u) * 4 + 0))) + _7968;
                            uint _7973 = 3u & _7944;
                            uint _7974 = 7u & _7944;
                            float _7978 = _7951 - heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_313 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_7930, _7931), 0u)).x;
                            float _7980 = 1.0f / _7978;
                            float _7981 = asfloat(heap_srv_raw(_7876).Load<uint>(shifted(_7876, (_498 >> 2u) * 4 + 0))) * _7980;
                            float _7986 = (-0.0f) - _7981;
                            float _7987 = (_244 && (_245 && ((1u == _7973) || ((2u == _7974) || (1u == (1u & (_7944 >> 6u))))))) ? _7986 : _7981;
                            uint _7988 = asuint(_7987);
                            float _7990 = abs(_7987);
                            float _7991 = _7969 * _7990;
                            float _7992 = _7991 + 0.0f;
                            float _7993 = _7970 * _7990;
                            float _7994 = _7993 + 0.0f;
                            float _7995 = _7971 * _7990;
                            float _7996 = _7995 + 0.0f;
                            uint _8129;
                            if (_330)
                            {
                                float _7998 = asfloat(_608) * _7992;
                                float _8000 = asfloat(_609) * _7992;
                                float _8002 = asfloat(_614) * _7994;
                                float _8003 = _8002 + _7998;
                                float _8005 = asfloat(_615) * _7994;
                                float _8006 = _8005 + _8000;
                                float _8008 = asfloat(_620) * _7996;
                                float _8009 = _8008 + _8003;
                                float _8011 = asfloat(_621) * _7996;
                                float _8012 = _8011 + _8006;
                                uint _8018 = asuint(asfloat(_39.Load<uint>((_597 >> 2u) * 4 + 0)));
                                uint4 _8022 = asuint(table_cbv(_8018, 9u));
                                uint4 _8027 = asuint(table_cbv(_8018, 10u));
                                uint4 _8032 = asuint(table_cbv(_8018, 11u));
                                uint4 _8037 = asuint(table_cbv(_8018, 15u));
                                uint4 _8042 = asuint(table_cbv(_8018, 14u));
                                uint4 _8047 = asuint(table_cbv(_8018, 13u));
                                float _8052 = asfloat(_8032.x) * _8009;
                                float _8053 = _8052 + asfloat(_8037.x);
                                float _8056 = asfloat(_8027.x) * _8009;
                                float _8057 = _8056 + asfloat(_8042.x);
                                float _8060 = asfloat(_8022.x) * _8009;
                                float _8061 = _8060 + asfloat(_8047.x);
                                float _8064 = asfloat(_8027.y) * _8012;
                                float _8065 = _8064 + asfloat(_8042.y);
                                float _8068 = asfloat(_8032.y) * _8012;
                                float _8069 = _8068 + asfloat(_8037.y);
                                float _8072 = asfloat(_8022.y) * _8012;
                                float _8073 = _8072 + asfloat(_8047.y);
                                float _8074 = abs(_8057);
                                float _8075 = abs(_8065);
                                uint _8077 = asuint(_8074);
                                uint _8078 = asuint(_8075);
                                float _8084 = (((_8077 | _8078) & 2147483647u) == 0u) ? asfloat(_8077 & _8078) : max(_8074, _8075);
                                float _8086 = abs(_8053);
                                float _8087 = abs(_8069);
                                uint _8089 = asuint(_8086);
                                uint _8090 = asuint(_8087);
                                float _8096 = (((_8089 | _8090) & 2147483647u) == 0u) ? asfloat(_8089 & _8090) : max(_8086, _8087);
                                float _8098 = abs(_8061);
                                float _8099 = abs(_8073);
                                uint _8101 = asuint(_8098);
                                uint _8102 = asuint(_8099);
                                float _8108 = (((_8101 | _8102) & 2147483647u) == 0u) ? asfloat(_8101 & _8102) : max(_8098, _8099);
                                uint _8111 = asuint(_8108) | asuint(_8084);
                                float _8115 = ((_8111 & 2147483647u) == 0u) ? asfloat(_8111) : min(_8108, _8084);
                                uint _8118 = asuint(_8115) | asuint(_8096);
                                float _8123 = (((_8118 & 2147483647u) == 0u) ? asfloat(_8118) : min(_8115, _8096)) * 16.666667938232421875f;
                                float _8124 = _8123 + (-7.0f);
                                _8129 = uint(_244 && (_245 && ((-1.0f) < _8124)));
                            }
                            else
                            {
                                _8129 = _571;
                            }
                            float _8138 = asfloat(2147483647u & _7988);
                            float _8139 = _901 * _8138;
                            float _8141 = 8.0f * _8139;
                            uint _8142 = asuint(_8141);
                            bool _8143 = 1u < (4294967293u + _7974);
                            float _8151 = 0.5f * ((((953267991u | _8142) & 2147483647u) == 0u) ? asfloat(953267991u & _8142) : max(9.9999997473787516355514526367188e-05f, _8141));
                            float _8155 = 255.0f * heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_878 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_7930, _7931), 0u)).w;
                            bool _8158 = 5u == (31u & uint(_8155));
                            bool _8159 = 1u != _7973;
                            bool _8161 = _8143 && (_8158 && _8159);
                            float _8164 = _935 + asfloat(_8161 ? _930 : _7973);
                            float _8168 = _942 + asfloat(_8161 ? asuint(_8164) : _7973);
                            bool _8177 = _244 && (_245 && (_8143 && (_8158 && (_8159 && (0.0f > asfloat(_8161 ? asuint(_8168) : _7973))))));
                            bool _8187 = 0u != _8129;
                            uint _14919;
                            uint _14920;
                            bool _16630;
                            bool _16944;
                            if (_330 ? false : (!_8187))
                            {
                                _14919 = 1065353216u;
                                _14920 = 1u;
                                _16944 = _16935;
                                _16630 = true;
                            }
                            else
                            {
                                float _8190 = asfloat(_8161 ? asuint(_8177 ? _957 : _729) : _730);
                                float _8191 = _927 * _8190;
                                uint _8192 = _124 & 65535u;
                                float _8193 = (-140.0f) + _8138;
                                uint _8199 = uint((uint64_t(_123) | (uint64_t(_8192) << 32ull)) >> 8ull);
                                float _8200 = asfloat(_8161 ? asuint(_8177 ? _953 : _727) : _728);
                                float _8201 = _932 * _8200;
                                float _8202 = _8201 + _8191;
                                float _8203 = 0.01666666753590106964111328125f * _8193;
                                float _8204 = clamp(_8203, 0.0f, 1.0f);
                                uint64_t _8206 = uint64_t(_8199) << 8ull;
                                float _8210 = asfloat(_8161 ? asuint(_8177 ? _961 : _732) : _733);
                                float _8211 = _939 * _8210;
                                float _8212 = _8211 + _8202;
                                uint _8213 = uint(_8206) | 48u;
                                float _8214 = (-2.0f) * _8204;
                                float _8215 = _8214 + 3.0f;
                                // The root load (header +48) is the constant 1: the root test's skip is gone, and an empty
                                // top level gives a miss through the query.
                                uint _8252 = 1u;
                                float _8253 = abs(_8212);
                                uint _8255 = asuint(_8253);
                                float _8262 = 0.5f * _8151;
                                float _8263 = _8204 * _8215;
                                float _8264 = _8151 * _8210;
                                uint _8265 = asuint(_8264);
                                float _8266 = _8151 * _8190;
                                float _8267 = 1.0f / ((((1036831949u | _8255) & 2147483647u) == 0u) ? asfloat(1036831949u & _8255) : max(0.100000001490116119384765625f, _8253));
                                float _8269 = _8151 * _8200;
                                float _8270 = _8204 * _8263;
                                float _8271 = 0.5f * _8264;
                                float _8272 = _8271 + _7996;
                                float _8273 = 0.5f * _8269;
                                float _8274 = _8273 + _7992;
                                float _8275 = 0.5f * _8266;
                                float _8276 = _8275 + _7994;
                                float _8277 = _8270 * (-5.0f);
                                float _8278 = _8277 + 8.5f;
                                float _8279 = 0.20000000298023223876953125f * _8267;
                                float _8280 = _8279 + _8262;
                                uint _8286 = countbits((WaveGetLaneIndex() >= 32u) ? 4294967295u : ((1u << (WaveGetLaneIndex() & 31u)) - 1u));
                                bool _8287 = int(_8252) > int(0u);
                                float _8288 = 4096.0f * _940;
                                float _8289 = _8288 + _8272;
                                float _8290 = 4096.0f * _928;
                                float _8291 = _8290 + _8276;
                                float _8292 = 4096.0f * _933;
                                float _8293 = _8292 + _8274;
                                float _8294 = _8280 + _8278;
                                bool _8298 = _244 && (_245 && (_330 ? _8287 : (_8187 && _8287)));
                                uint4 _8299 = WaveActiveBallot(_8298);
                                uint _8300 = _8299.x;
                                bool _8301 = !_8287;
                                uint site3_contribution = 0u;
                                uint site3_geometry = 0u;
                                uint _11444;
                                uint _11445;
                                bool _16632;
                                bool _16938;
                                if (_330 ? _8301 : (_8187 ? _8301 : true))
                                {
                                    _11444 = 0u;
                                    _11445 = 0u;
                                    _16938 = _16935;
                                    _16632 = true;
                                }
                                else
                                {
                                    // Site 3 (console E 0x2D18, X 0x3B30): site 1 for the neighbouring pixel, as a host ray query
                                    // of structure view 0. The ray: origin v17 v18 v19, direction v14 v15 v16, t min v23 (0x36D0),
                                    // t max v28 = 4096 - v23 (0x36D8). As site 1 otherwise. Outputs at X: v25 (triangle) and v26
                                    // (instance) committed ? 1 : 0, and the committed hit's fields for the reads after X.
                                    float rq_tmin = _8262;
                                    float rq_tmax = 4096.0f - _8262;
                                    float3 rq_origin = float3(_8293, _8291, _8289);
                                    float3 rq_direction = float3(_932, _927, _939);
                                    bool rq_hit = false;
                                    float rq_t = 0.0f;
                                    uint rq_contribution = 0u;
                                    uint rq_geometry = 0u;
                                    if ((rq_tmin < rq_tmax) && !any(isnan(rq_origin)) && !any(isnan(rq_direction)))
                                    {
                                        uint rq_count = 0u;
                                        RayQuery<RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> rq;
                                        RayDesc rq_ray = { rq_origin, rq_tmin, rq_direction, rq_tmax };
                                        rq.TraceRayInline(sceneP, RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 0xA0u, rq_ray);
                                        while (rq.Proceed())
                                        {
                                            // The walk's stop: it counts its passes (v27) and ends the lane with nothing committed when
                                            // !(0xFFFF > count) (0x3A54); this loop counts its candidates and stops at the same test.
                                            rq_count += 1u;
                                            if (!(65535u > rq_count))
                                            {
                                                rq.Abort();
                                                break;
                                            }
                                            // A non-opaque candidate: the body (C..J) decides; its commit ends the walk.
                                            if ((rq.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE) && candidate_commits(rq.CandidateTriangleRayT(),
                                                rq.CandidateInstanceContributionToHitGroupIndex(), rq.CandidateGeometryIndex(), rq.CandidateInstanceID(),
                                                rq_origin, rq_direction, _968, _973, _978))
                                            {
                                                rq.CommitNonOpaqueTriangleHit();
                                                break;
                                            }
                                        }
                                        rq_hit = rq.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                        rq_t = rq.CommittedRayT();
                                        rq_contribution = 0u;
                                        rq_geometry = 0u;
                                        // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                        [branch] if (rq_hit)
                                        {
                                            rq_contribution = rq.CommittedInstanceContributionToHitGroupIndex();
                                            rq_geometry = rq.CommittedGeometryIndex();
                                        }
                                    }
                                    _11444 = rq_hit ? 1u : 0u;
                                    _11445 = rq_hit ? 1u : 0u;
                                    site3_contribution = rq_contribution;
                                    site3_geometry = rq_geometry;
                                    _16938 = _16935;
                                    _16632 = true;
                                }
                                uint _16718;
                                uint _16721;
                                bool _16943;
                                bool _16958;
                                if (_16632)
                                {
                                    uint _11679;
                                    uint _11680;
                                    if (0u != _11444)
                                    {
                                        uint64_t _11451 = uint64_t(_11445 >> 3u) << 6ull;
                                        uint _11452 = uint(_11451);
                                        uint _11455 = _11452 + (_123 & 4294967040u);
                                        bool _11460 = 0u != _11445;
                                        uint _11461 = 52u | _11455;
                                        uint _11464 = ((((_8192 & 255u) + uint(_11451 >> 32ull)) + uint(_11455 < _11452)) & 255u) << 16u;
                                        // instance +52 of the committed hit
                                        uint _11496 = site3_contribution;
                                        uint _11592;
                                        if (_11460 ? false : true)
                                        {
                                            _11592 = 0u;
                                        }
                                        else
                                        {
                                            uint _11500 = 60u | _11455;
                                            // instance +60, a base for triangle +48's address only: no value
                                            uint _11534 = 0u;
                                            uint64_t _11538 = uint64_t(_11444 >> 3u) << 6ull;
                                            uint64_t _11543 = uint64_t(asuint(asfloat(_11534))) << 8ull;
                                            uint _11544 = uint(_11543);
                                            uint _11547 = _11544 + uint(_11538);
                                            uint _11553 = 48u | _11547;
                                            // triangle +48 >> 8 of the committed hit: its geometry index
                                            _11592 = site3_geometry;
                                        }
                                        uint _11599 = min(asuint(asfloat(_39.Load<uint>((_301 >> 2u) * 4 + 0))), 999999u);
                                        uint _11608 = (16383u & (_11592 + asuint(asfloat(_11496)))) * 116u;
                                        uint _11615 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
                                        uint _11676;
                                        if (asuint(asfloat(heap_srv_raw(_11599).Load<uint>(shifted(_11599, (min(1808u, 2147483584u) >> 2u) * 4 + 0)))) == asuint(asfloat(heap_srv_raw(_11615).Load<uint>(shifted(_11615, (min((_11608 + 8u), 2147483584u) >> 2u) * 4 + 0)))))
                                        {
                                            uint _11630 = min(asuint(asfloat(_39.Load<uint>((_973 >> 2u) * 4 + 0))), 999999u);
                                            uint _11637 = asuint(asfloat(heap_srv_raw(_11630).Load<uint>(shifted(_11630, (min((_11608 + 88u), 2147483584u) >> 2u) * 4 + 0))));
                                            uint _11639 = _11637 >> 9u;
                                            uint _11640 = _11637 >> 18u;
                                            float _11653 = exp2(float(int((_11637 >> 27u) - 24u)));
                                            float _11658 = float(510u & _11639) * _11653;
                                            float _11659 = float(510u & _11637) * _11653;
                                            float _11660 = float(510u & _11640) * _11653;
                                            float _11663 = asfloat((1u == (1u & _11639)) ? 3212836864u : 1065353216u) * _11658;
                                            float _11665 = asfloat((1u == (1u & _11637)) ? 3212836864u : 1065353216u) * _11659;
                                            float _11667 = asfloat((1u == (1u & _11640)) ? 3212836864u : 1065353216u) * _11660;
                                            float _11668 = _11663 * _11663;
                                            float _11669 = _11665 * _11665;
                                            float _11670 = _11669 + _11668;
                                            float _11671 = _11667 * _11667;
                                            float _11672 = _11671 + _11670;
                                            _11676 = (sqrt(_11672) > _8141) ? 4294967295u : 0u;
                                        }
                                        else
                                        {
                                            _11676 = 0u;
                                        }
                                        _11679 = uint(4294967295u == _11676);
                                        _11680 = 4294967295u;
                                    }
                                    else
                                    {
                                        _11679 = 0u;
                                        _11680 = 0u;
                                    }
                                    bool _11681 = 4294967295u == _11680;
                                    uint _14877;
                                    uint _14878;
                                    uint _14879;
                                    uint _14880;
                                    bool _16640;
                                    bool _16942;
                                    if (_11681)
                                    {
                                        _14877 = 953267991u;
                                        _14878 = 953267991u;
                                        _14879 = 0u;
                                        _14880 = 953267991u;
                                        _16942 = _16938;
                                        _16640 = true;
                                    }
                                    else
                                    {
                                        uint _11682 = _126 & 65535u;
                                        uint _11688 = uint((uint64_t(_125) | (uint64_t(_11682) << 32ull)) >> 8ull);
                                        float _11689 = 4096.0f - _8294;
                                        uint _11690 = asuint(_11689);
                                        uint64_t _11692 = uint64_t(_11688) << 8ull;
                                        uint _11696 = uint(_11692) | 48u;
                                        // The root load (header +48) is the constant 1: the root test's skip is gone, and an empty
                                        // top level gives a miss through the query.
                                        uint _11733 = 1u;
                                        bool _11734 = int(_11733) > int(0u);
                                        uint4 _11735 = WaveActiveBallot(_11734);
                                        uint _11736 = _11735.x;
                                        uint _14863;
                                        uint _14864;
                                        bool _16642;
                                        bool _16941;
                                        if (_11734)
                                        {
                                            // Site 4 (console E 0x3DB0, X 0x4BB8): site 2 for the neighbouring pixel, as a host ray query
                                            // of structure view 1. The ray: site 3's origin and direction, t min v21 (0x4768), t max
                                            // v22 = 4096 - v21 (0x3D28, 0x4770). Outputs at X: v26 (triangle) committed ? 1 : 0; v22 the
                                            // committed t, else its value at E.
                                            float rq_tmin = (_8294 > 0.0f || isnan(_8294)) ? _8294 : 0.0f;
                                            float rq_tmax = asfloat(_11690);
                                            float3 rq_origin = float3(_8293, _8291, _8289);
                                            float3 rq_direction = float3(_932, _927, _939);
                                            bool rq_hit = false;
                                            float rq_t = 0.0f;
                                            uint rq_contribution = 0u;
                                            uint rq_geometry = 0u;
                                            if ((rq_tmin < rq_tmax) && !any(isnan(rq_origin)) && !any(isnan(rq_direction)))
                                            {
                                                uint rq_count = 0u;
                                                RayQuery<RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES | RAY_FLAG_SKIP_PROCEDURAL_PRIMITIVES> rq;
                                                RayDesc rq_ray = { rq_origin, rq_tmin, rq_direction, rq_tmax };
                                                rq.TraceRayInline(sceneQ, RAY_FLAG_ACCEPT_FIRST_HIT_AND_END_SEARCH | RAY_FLAG_CULL_BACK_FACING_TRIANGLES, 0xA0u, rq_ray);
                                                while (rq.Proceed())
                                                {
                                                    // The walk's stop: it counts its passes (v27) and ends the lane with nothing committed when
                                                    // !(0xFFFF > count) (0x4AE4); this loop counts its candidates and stops at the same test.
                                                    rq_count += 1u;
                                                    if (!(65535u > rq_count))
                                                    {
                                                        rq.Abort();
                                                        break;
                                                    }
                                                    // A non-opaque candidate: the body (C..J) decides; its commit ends the walk.
                                                    if ((rq.CandidateType() == CANDIDATE_NON_OPAQUE_TRIANGLE) && candidate_commits(rq.CandidateTriangleRayT(),
                                                        rq.CandidateInstanceContributionToHitGroupIndex(), rq.CandidateGeometryIndex(), rq.CandidateInstanceID(),
                                                        rq_origin, rq_direction, _968, _973, _978))
                                                    {
                                                        rq.CommitNonOpaqueTriangleHit();
                                                        break;
                                                    }
                                                }
                                                rq_hit = rq.CommittedStatus() == COMMITTED_TRIANGLE_HIT;
                                                rq_t = rq.CommittedRayT();
                                                rq_contribution = 0u;
                                                rq_geometry = 0u;
                                                // Only a committed triangle has these; without one the read is undefined, and can end the device on RDNA 4.
                                                [branch] if (rq_hit)
                                                {
                                                    rq_contribution = rq.CommittedInstanceContributionToHitGroupIndex();
                                                    rq_geometry = rq.CommittedGeometryIndex();
                                                }
                                            }
                                            _14863 = rq_hit ? asuint(rq_t) : _11690;
                                            _14864 = rq_hit ? 1u : 0u;
                                            _16941 = _16938;
                                            _16642 = true;
                                        }
                                        else
                                        {
                                            _14863 = _11690;
                                            _14864 = 0u;
                                            _16941 = _16938;
                                            _16642 = true;
                                        }
                                        uint _16722;
                                        uint _16723;
                                        uint _16724;
                                        uint _16725;
                                        bool _16960;
                                        if (_16642)
                                        {
                                            bool _14865 = 0u != _14864;
                                            float _14867 = asfloat(_14863);
                                            _16722 = _14865 ? asuint(mad(_939, _14867, _8289)) : 953267991u;
                                            _16723 = _14865 ? asuint(mad(_927, _14867, _8291)) : 953267991u;
                                            _16724 = uint(_14865);
                                            _16725 = _14865 ? asuint(mad(_932, _14867, _8293)) : 953267991u;
                                            _16960 = true;
                                        }
                                        else
                                        {
                                            _16722 = _16702;
                                            _16723 = _16702;
                                            _16724 = _16702;
                                            _16725 = _16702;
                                            _16960 = false;
                                        }
                                        _14877 = _16722;
                                        _14878 = _16723;
                                        _14879 = _16724;
                                        _14880 = _16725;
                                        _16942 = _16941;
                                        _16640 = _16960;
                                    }
                                    uint _16717;
                                    uint _16720;
                                    bool _16957;
                                    if (_16640)
                                    {
                                        bool _14881 = 0u != _14879;
                                        bool _14882 = !_11681;
                                        uint _16716;
                                        uint _16719;
                                        if (_14881 ? false : _14882)
                                        {
                                            _16716 = 1065353216u;
                                            _16719 = _11679;
                                        }
                                        else
                                        {
                                            bool _14885 = (0u == _14879) ? false : _14882;
                                            bool _14887 = _14881 ? _14885 : (_11681 && _14885);
                                            float _14888 = asfloat(_14880);
                                            float _14889 = _14888 * _14888;
                                            float _14894 = asfloat(_14878);
                                            float _14899 = asfloat(_14877);
                                            float _14909 = (-200.0f) + asfloat(_14887 ? asuint(sqrt(asfloat(_14887 ? asuint(mad(_14899, _14899, asfloat(_14887 ? asuint(mad(_14894, _14894, asfloat(_14887 ? asuint((_14888 == 0.0f) ? 0.0f : _14889) : _616))) : _616))) : _616))) : _610);
                                            float _14912 = asfloat(_14887 ? asuint(_14909) : _610);
                                            float _14913 = (-0.01666666753590106964111328125f) * _14912;
                                            _16716 = _14887 ? asuint(clamp((_14912 == 0.0f) ? 0.0f : _14913, 0.0f, 1.0f)) : 0u;
                                            _16719 = _11679;
                                        }
                                        _16717 = _16716;
                                        _16720 = _16719;
                                        _16957 = true;
                                    }
                                    else
                                    {
                                        _16717 = _16702;
                                        _16720 = _16702;
                                        _16957 = false;
                                    }
                                    _16718 = _16717;
                                    _16721 = _16720;
                                    _16943 = _16942;
                                    _16958 = _16957;
                                }
                                else
                                {
                                    _16718 = _16702;
                                    _16721 = _16702;
                                    _16943 = _16938;
                                    _16958 = false;
                                }
                                _14919 = _16718;
                                _14920 = _16721;
                                _16944 = _16943;
                                _16630 = _16958;
                            }
                            uint _16701;
                            uint _16704;
                            uint _16706;
                            uint _16708;
                            uint _16710;
                            uint _16712;
                            uint _16714;
                            bool _16954;
                            if (_16630)
                            {
                                float _14922 = asfloat(_14919) + _7809;
                                float _14923 = _14922 * 0.5f;
                                uint _14937;
                                if (_7852)
                                {
                                    _14937 = 4294967295u;
                                }
                                else
                                {
                                    _14937 = (_244 && (_245 && (uint(countbits(WaveActiveBallot(_244 && (_245 && (0u != _14920))).x) != 0u) != 0u))) ? 4294967295u : 0u;
                                }
                                _16701 = _7931;
                                _16704 = _7930;
                                _16706 = asuint(_7952);
                                _16708 = asuint(_7954);
                                _16710 = _7988;
                                _16712 = asuint(_14923);
                                _16714 = uint(_244 && (_245 && (4294967295u == _14937)));
                                _16954 = true;
                            }
                            else
                            {
                                _16701 = _16702;
                                _16704 = _16702;
                                _16706 = _16702;
                                _16708 = _16702;
                                _16710 = _16702;
                                _16712 = _16702;
                                _16714 = _16702;
                                _16954 = false;
                            }
                            _16703 = _16701;
                            _16705 = _16704;
                            _16707 = _16706;
                            _16709 = _16708;
                            _16711 = _16710;
                            _16713 = _16712;
                            _16715 = _16714;
                            _16945 = _16944;
                            _16955 = _16954;
                        }
                        else
                        {
                            _16703 = _7805;
                            _16705 = _7806;
                            _16707 = _474;
                            _16709 = _475;
                            _16711 = _718;
                            _16713 = _7785;
                            _16715 = _7855;
                            _16945 = _16935;
                            _16955 = true;
                        }
                        _14942 = _16703;
                        _14943 = _16705;
                        _14944 = _16707;
                        _14945 = _16709;
                        _14946 = _16711;
                        _14947 = _16713;
                        _14948 = _16715;
                        _16946 = _16945;
                        _16628 = _16955;
                    }
                    if (_16628)
                    {
                        uint _14949 = WaveReadLaneFirst(_14948);
                        bool _14950 = _14949 != 0u;
                        uint _15871;
                        uint _15872;
                        if (_14950)
                        {
                            _15871 = _14947;
                            _15872 = (_244 && (_245 && _14950)) ? 0u : 1065353216u;
                        }
                        else
                        {
                            uint _14959 = min(asuint(asfloat(_39.Load<uint>((_313 >> 2u) * 4 + 0))), 999999u);
                            uint _14962 = 1u | _14943;
                            uint _14975 = 1u | _14942;
                            float _14977 = mad(asfloat(_14944), -2.0f, 1.0f);
                            float _14979 = mad(asfloat(_14945), 2.0f, -1.0f);
                            float4 _14982 = heap_tex2d(_14959).Load(int3(uint2(_7803, _7804), 0u));
                            float _14984 = _14982.x;
                            uint _14985 = asuint(_14984);
                            float4 _14986 = heap_tex2d(_14959).Load(int3(uint2(_14962, _7804), 0u));
                            float _14988 = _14986.x;
                            uint _14989 = asuint(_14988);
                            float4 _14990 = heap_tex2d(_14959).Load(int3(uint2(_7803, _14975), 0u));
                            float _14992 = _14990.x;
                            uint _14993 = asuint(_14992);
                            float4 _14994 = heap_tex2d(_14959).Load(int3(uint2(_14962, _14975), 0u));
                            float _14996 = _14994.x;
                            uint _14997 = asuint(_14996);
                            uint _15003 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
                            float _15008 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_526 >> 2u) * 4 + 0)));
                            float _15012 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_532 >> 2u) * 4 + 0)));
                            float _15016 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_537 >> 2u) * 4 + 0)));
                            float _15020 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_544 >> 2u) * 4 + 0)));
                            float _15024 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_509 >> 2u) * 4 + 0)));
                            float _15028 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_514 >> 2u) * 4 + 0)));
                            float _15032 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_520 >> 2u) * 4 + 0)));
                            float _15036 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_550 >> 2u) * 4 + 0)));
                            float _15040 = asfloat(heap_srv_raw(_15003).Load<uint>(shifted(_15003, (_556 >> 2u) * 4 + 0)));
                            uint4 _15055 = asuint(table_cbv(asuint(asfloat(_39.Load<uint>((min((((_89 + 448u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 16u));
                            uint _15063 = min(asuint(asfloat(_39.Load<uint>((_301 >> 2u) * 4 + 0))), 999999u);
                            float _15073 = mad(_15008, _14979, mad(_15012, _14977, _15016));
                            float _15076 = _15073 * _729;
                            float _15083 = asfloat(_15055.x);
                            float _15084 = asfloat(_15055.y) - _15083;
                            float _15087 = 1.0f / _15084;
                            float _15091 = abs(asfloat(_14946)) - _15083;
                            float _15093 = 1.0f - abs(mad(mad(_15020, _14979, mad(_15036, _14977, _15040)), _732, mad(mad(_15024, _14979, mad(_15028, _14977, _15032)), _727, ((_15073 == 0.0f) || (_729 == 0.0f)) ? 0.0f : _15076)));
                            bool _15094 = 1u == (1u & (asuint(asfloat(heap_srv_raw(_15063).Load<uint>(shifted(_15063, (_331 >> 2u) * 4 + 0)))) ^ ((_14942 ^ _14943) >> 1u)));
                            float _15095 = _15093 * _15093;
                            float _15097 = (_15093 == 0.0f) ? 0.0f : _15095;
                            float _15098 = _15091 * _15087;
                            uint _15106 = (_244 && (_245 && _15094)) ? 4286578687u : 2139095039u;
                            float _15117 = 4.0f * mad(5.0f, _15097, 1.0f);
                            uint _15119 = uint(int(mad(12.0f, clamp(((_15091 == 0.0f) || (_15087 == 0.0f)) ? 0.0f : _15098, 0.0f, 1.0f), 4.0f)));
                            bool _15121 = _244 && (_245 && (3u == (7u & asuint(heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_584 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_14943, _14942), 0u)).y))));
                            uint _15124 = _15121 ? 1024416809u : asuint(mad(_15097, 0.00999999977648258209228515625f, 0.02500000037252902984619140625f));
                            float _15126 = float(int(_15119));
                            uint _15131 = (_244 && (_245 && (0.0f == _14984))) ? _15106 : _14985;
                            uint _15135 = (_244 && (_245 && (0.0f == _14988))) ? _15106 : _14989;
                            float _15136 = asfloat(_15135);
                            float _15137 = asfloat(_15131);
                            bool _15138 = _15136 > _15137;
                            bool _15143 = _15094 ? (!_15138) : true;
                            bool _15145 = _15094 ? false : (_15136 < _15137);
                            uint _15148 = _15143 ? (_15145 ? _15135 : _15131) : _15135;
                            uint _15152 = (_244 && (_245 && (0.0f == _14992))) ? _15106 : _14993;
                            float _15153 = asfloat(_15152);
                            float _15154 = asfloat(_15148);
                            bool _15155 = _15153 > _15154;
                            bool _15159 = _15094 ? false : (_15153 < _15154);
                            uint _15164 = (_15094 ? (!_15155) : true) ? (_15159 ? _15152 : _15148) : _15152;
                            uint _15168 = (_244 && (_245 && (0.0f == _14996))) ? _15106 : _14997;
                            float _15169 = asfloat(_15168);
                            float _15170 = asfloat(_15164);
                            bool _15171 = _15169 > _15170;
                            bool _15175 = _15094 ? false : (_15169 < _15170);
                            uint _15176 = _15175 ? 3u : ((_15094 && _15171) ? 3u : (_15159 ? 2u : ((_15094 && _15155) ? 2u : (_15145 ? 1u : (_15143 ? 0u : ((_15094 && _15138) ? 1u : _15119))))));
                            uint _15211;
                            uint _15212;
                            uint _15213;
                            if (0u != _15176)
                            {
                                float _15184 = 1.0f / abs(asfloat((_15094 ? (!_15171) : true) ? (_15175 ? _15168 : _15164) : _15168));
                                float _15186 = (-0.0f) - abs(_14984);
                                float _15187 = mad(_15186, _15184, 1.0f);
                                bool _15191 = abs(_15187) >= asfloat(_15124);
                                _15211 = _15191 ? ((_15176 & 1u) | _7803) : _7803;
                                _15212 = _15191 ? ((_15191 ? (_15176 >> 1u) : _15124) | _7804) : _7804;
                                _15213 = _15191 ? ((_244 && (_245 && (_15191 && (3u == _15176)))) ? _14997 : (_15191 ? ((_244 && (_245 && (_15191 && (2u == _15176)))) ? _14993 : _14989) : asuint(_15187))) : _14985;
                            }
                            else
                            {
                                _15211 = _7803;
                                _15212 = _7804;
                                _15213 = _14985;
                            }
                            uint _15232 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
                            float _15237 = asfloat(heap_srv_raw(_15232).Load<uint>(shifted(_15232, (_213 >> 2u) * 4 + 0)));
                            float _15241 = asfloat(heap_srv_raw(_15232).Load<uint>(shifted(_15232, (_219 >> 2u) * 4 + 0)));
                            float _15245 = asfloat(heap_srv_raw(_15232).Load<uint>(shifted(_15232, (_225 >> 2u) * 4 + 0)));
                            float _15249 = asfloat(heap_srv_raw(_15232).Load<uint>(shifted(_15232, (_231 >> 2u) * 4 + 0)));
                            float _15252 = 0.5f + float(_15211);
                            float _15253 = 0.5f + float(_15212);
                            float4 _15254 = heap_tex2d(min(asuint(asfloat(_39.Load<uint>((min((((_89 + 288u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_15211, _15212), 0u));
                            float _15258 = _15254.y + _15253;
                            float _15259 = _15254.x + _15252;
                            float _15260 = _15249 * _15258;
                            bool _15261 = _15249 == 0.0f;
                            float _15264 = (_15261 || (_15258 == 0.0f)) ? 0.0f : _15260;
                            float _15265 = _15245 * _15259;
                            bool _15266 = _15245 == 0.0f;
                            float _15269 = (_15266 || (_15259 == 0.0f)) ? 0.0f : _15265;
                            float _15271 = mad(_15269, 2.0f, -1.0f);
                            bool _15273 = abs(mad(_15264, 2.0f, -1.0f)) < 1.0f;
                            bool _15275 = abs(_15271) < 1.0f;
                            uint _16698;
                            uint _16700;
                            if (_15273 ? (!_15275) : true)
                            {
                                _16698 = _14947;
                                _16700 = 1065353216u;
                            }
                            else
                            {
                                uint _15287 = min(asuint(asfloat(_39.Load<uint>((min(((_89 >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u);
                                uint _15328 = asuint(heap_tex2d(min(asuint(asfloat(_39.Load<uint>((_584 >> 2u) * 4 + 0))), 999999u)).Load(int3(uint2(_15211, _15212), 0u)).y);
                                float _15329 = _15241 * 0.5f;
                                float _15331 = (_15241 == 0.0f) ? 0.0f : _15329;
                                float _15334 = 1.0f + floor(mad(_15237, _15269, -0.5f));
                                float _15335 = 1.0f + floor(mad(_15241, _15264, -0.5f));
                                float _15336 = mad(_15331, _15264, -0.25f);
                                float _15338 = 1.0f / _15331;
                                float _15339 = _15237 * 0.5f;
                                float _15341 = (_15237 == 0.0f) ? 0.0f : _15339;
                                float _15342 = _15245 * _15334;
                                float _15346 = _15249 * _15335;
                                float _15351 = _15253 + _15253;
                                float _15352 = mad(_15341, _15269, -0.25f);
                                float _15353 = 1.0f / _15341;
                                float4 _15357 = heap_tex2d(min(asuint(asfloat(_39.Load<uint>((min((((_89 + 256u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).GatherRed(_56, float2((_15266 || (_15334 == 0.0f)) ? 0.0f : _15342, (_15261 || (_15335 == 0.0f)) ? 0.0f : _15346));
                                float _15362 = 1.0f + floor(_15336);
                                float _15363 = (-0.0f) - _15351;
                                float _15364 = mad(_15363, _15249, 1.0f);
                                float _15366 = _15252 + _15252;
                                uint _15372 = min(asuint(asfloat(_39.Load<uint>((_97 >> 2u) * 4 + 0))), 999999u);
                                float _15378 = asfloat(heap_srv_raw(_15372).Load<uint>(shifted(_15372, (min(4u, 2147483584u) >> 2u) * 4 + 0)));
                                float _15382 = asfloat(heap_srv_raw(_15372).Load<uint>(shifted(_15372, (_498 >> 2u) * 4 + 0)));
                                uint _15392 = asuint(asfloat(_39.Load<uint>((_258 >> 2u) * 4 + 0)));
                                uint4 _15396 = asuint(table_cbv(_15392, 0u));
                                uint4 _15402 = asuint(table_cbv(_15392, 1u));
                                uint4 _15408 = asuint(table_cbv(_15392, 2u));
                                uint4 _15414 = asuint(table_cbv(_15392, 3u));
                                float _15418 = frac(_15336);
                                float _15420 = (_15418 >= 1.0f) ? 0.999999940395355224609375f : _15418;
                                float _15422 = 1.0f + floor(_15352);
                                float _15423 = 1.0f - mad(_15249, _15258, _15264);
                                float _15424 = _15362 * _15338;
                                float _15429 = mad(_15366, _15245, -1.0f);
                                float _15430 = frac(_15352);
                                float _15432 = (_15430 >= 1.0f) ? 0.999999940395355224609375f : _15430;
                                float _15433 = _15422 * _15353;
                                float _15438 = 1.0f - _15420;
                                float _15441 = 1.0f - _15432;
                                float4 _15444 = heap_tex2d(min(asuint(asfloat(_39.Load<uint>((min((((_89 + 192u) >> 5u) << 2u), 2147483584u) >> 2u) * 4 + 0))), 999999u)).GatherRed(_56, float2(((_15422 == 0.0f) || (_15353 == 0.0f)) ? 0.0f : _15433, ((_15362 == 0.0f) || (_15338 == 0.0f)) ? 0.0f : _15424));
                                uint _15446 = asuint(_15444.x);
                                uint _15448 = asuint(_15444.y);
                                uint _15450 = asuint(_15444.z);
                                uint _15452 = asuint(_15444.w);
                                float _15453 = _15438 * _15432;
                                bool _15454 = _15438 == 0.0f;
                                bool _15455 = _15432 == 0.0f;
                                float _15457 = (_15454 || _15455) ? 0.0f : _15453;
                                float _15469 = asfloat(heap_srv_raw(_15287).Load<uint>(shifted(_15287, (min(276u, 2147483584u) >> 2u) * 4 + 0)));
                                float _15475 = asfloat(heap_srv_raw(_15287).Load<uint>(shifted(_15287, (min(280u, 2147483584u) >> 2u) * 4 + 0)));
                                float _15476 = mad(_15008, _15429, mad(_15012, _15364, _15016));
                                float _15477 = _15438 * _15441;
                                bool _15478 = _15441 == 0.0f;
                                float _15480 = (_15454 || _15478) ? 0.0f : _15477;
                                float _15481 = mad(_15024, _15429, mad(_15028, _15364, _15032));
                                float _15482 = asfloat(heap_srv_raw(_15372).Load<uint>(shifted(_15372, (_503 >> 2u) * 4 + 0))) + 1.0f;
                                float _15493 = _15482 - asfloat(_15213);
                                float _15495 = mad(asfloat(_15402.x), _15271, mad(asfloat(_15402.y), _15423, asfloat(_15402.z)));
                                float _15497 = mad(asfloat(_15396.x), _15271, mad(asfloat(_15396.y), _15423, asfloat(_15396.z)));
                                float _15499 = mad(asfloat(_15408.x), _15271, mad(asfloat(_15408.y), _15423, asfloat(_15408.z)));
                                float _15500 = _15420 * _15432;
                                bool _15501 = _15420 == 0.0f;
                                float _15503 = (_15501 || _15455) ? 0.0f : _15500;
                                float _15504 = 1.0f / _15493;
                                float _15506 = _15441 * _15420;
                                float _15508 = (_15478 || _15501) ? 0.0f : _15506;
                                float _15509 = 1.0f / _15241;
                                float _15510 = mad(_15020, _15429, mad(_15036, _15364, _15040));
                                float _15511 = _15382 * _15504;
                                float _15515 = ((_15382 == 0.0f) || (_15504 == 0.0f)) ? 0.0f : _15511;
                                float _15529 = (-0.0f) - _15515;
                                float _15530 = (_244 && (_245 && (_15273 && (_15275 && ((1u == (3u & _15328)) || ((2u == (7u & _15328)) || (1u == (1u & (_15328 >> 6u))))))))) ? _15529 : _15515;
                                float _15531 = abs(_15357.w);
                                float _15532 = _15497 * _15531;
                                bool _15533 = _15497 == 0.0f;
                                bool _15534 = _15531 == 0.0f;
                                float _15537 = _15499 * _15531;
                                bool _15538 = _15499 == 0.0f;
                                float _15541 = _15495 * _15531;
                                bool _15542 = _15495 == 0.0f;
                                float _15545 = abs(_15357.z);
                                float _15546 = _15495 * _15545;
                                bool _15547 = _15545 == 0.0f;
                                float _15550 = abs(_15357.x);
                                float _15551 = _15495 * _15550;
                                bool _15552 = _15550 == 0.0f;
                                float _15555 = _15499 * _15545;
                                float _15558 = abs(_15357.y);
                                float _15559 = _15495 * _15558;
                                bool _15560 = _15558 == 0.0f;
                                float _15563 = _15497 * _15545;
                                float _15566 = abs(_15530);
                                float _15567 = (-0.0f) - ((_15542 || _15547) ? 0.0f : _15546);
                                float _15569 = _15499 * _15558;
                                float _15572 = (-0.0f) - ((_15538 || _15547) ? 0.0f : _15555);
                                float _15574 = _15497 * _15550;
                                float _15577 = _15497 * _15558;
                                float _15580 = _15499 * _15550;
                                float _15583 = (-0.0f) - ((_15542 || _15560) ? 0.0f : _15559);
                                float _15585 = (-0.0f) - ((_15542 || _15534) ? 0.0f : _15541);
                                float _15587 = (-0.0f) - ((_15542 || _15552) ? 0.0f : _15551);
                                float _15589 = (-0.0f) - ((_15533 || _15547) ? 0.0f : _15563);
                                float _15591 = asfloat(_15414.y);
                                float _15592 = _15591 + mad(_15476, _15566, _15567);
                                float _15593 = (-0.0f) - ((_15533 || _15560) ? 0.0f : _15577);
                                float _15595 = _15591 + mad(_15476, _15566, _15583);
                                float _15596 = (-0.0f) - ((_15538 || _15560) ? 0.0f : _15569);
                                float _15598 = (-0.0f) - ((_15538 || _15534) ? 0.0f : _15537);
                                float _15600 = asfloat(_15414.x);
                                float _15601 = _15600 + mad(_15481, _15566, _15589);
                                float _15602 = _15469 * _15592;
                                bool _15603 = _15469 == 0.0f;
                                bool _15604 = _15592 == 0.0f;
                                float _15607 = _15592 * _15592;
                                float _15609 = _15600 + mad(_15481, _15566, _15593);
                                float _15610 = (-0.0f) - ((_15538 || _15552) ? 0.0f : _15580);
                                float _15612 = _15469 * _15595;
                                bool _15613 = _15595 == 0.0f;
                                float _15616 = _15595 * _15595;
                                float _15618 = (-0.0f) - ((_15533 || _15552) ? 0.0f : _15574);
                                float _15620 = _15591 + mad(_15476, _15566, _15585);
                                float _15621 = (-0.0f) - ((_15533 || _15534) ? 0.0f : _15532);
                                float _15623 = _15591 + mad(_15476, _15566, _15587);
                                float _15624 = (-0.0f) - asfloat(heap_srv_raw(_15287).Load<uint>(shifted(_15287, (min(272u, 2147483584u) >> 2u) * 4 + 0)));
                                float _15625 = (-0.0f) - ((_15603 || _15604) ? 0.0f : _15602);
                                float _15627 = asfloat(_15414.z);
                                float _15628 = _15627 + mad(_15510, _15566, _15572);
                                float _15630 = _15627 + mad(_15510, _15566, _15596);
                                float _15631 = (-0.0f) - ((_15603 || _15613) ? 0.0f : _15612);
                                float _15634 = _15600 + mad(_15481, _15566, _15621);
                                float _15635 = _15469 * _15620;
                                bool _15636 = _15620 == 0.0f;
                                float _15639 = _15620 * _15620;
                                float _15641 = _15469 * _15623;
                                bool _15642 = _15623 == 0.0f;
                                float _15645 = _15600 + mad(_15481, _15566, _15618);
                                float _15646 = _15623 * _15623;
                                float _15648 = (-0.0f) - _15628;
                                float _15649 = mad(_15648, _15475, mad(_15601, _15624, _15625));
                                float _15651 = (-0.0f) - _15630;
                                float _15652 = mad(_15651, _15475, mad(_15609, _15624, _15631));
                                float _15655 = _15627 + mad(_15510, _15566, _15598);
                                float _15656 = (-0.0f) - ((_15603 || _15636) ? 0.0f : _15635);
                                float _15659 = _15627 + mad(_15510, _15566, _15610);
                                float _15660 = (-0.0f) - ((_15603 || _15642) ? 0.0f : _15641);
                                float _15663 = _15566 * _15378;
                                float _15667 = ((_15566 == 0.0f) || (_15378 == 0.0f)) ? 0.0f : _15663;
                                float _15668 = (-0.0f) - _15649;
                                float _15670 = (-0.0f) - _15652;
                                float _15679 = (-0.0f) - _15655;
                                float _15680 = mad(_15679, _15475, mad(_15634, _15624, _15656));
                                float _15682 = (-0.0f) - _15659;
                                float _15683 = mad(_15682, _15475, mad(_15645, _15624, _15660));
                                float _15686 = _15667 * _15509;
                                float _15690 = ((_15667 == 0.0f) || (_15509 == 0.0f)) ? 0.0f : _15686;
                                float _15693 = asfloat(_15121 ? 1109393408u : asuint(_15117)) * asfloat((_244 && (_245 && (_15273 && (_15275 && (0.0f > _15530))))) ? 1073741824u : 1094713344u);
                                float _15694 = (-0.0f) - _15680;
                                float _15696 = (-0.0f) - _15683;
                                uint _15700 = (_15450 >> 8u) & 15u;
                                float _15701 = _15693 * _15690;
                                float _15705 = ((_15693 == 0.0f) || (_15690 == 0.0f)) ? 0.0f : _15701;
                                uint _15707 = (_15448 >> 8u) & 15u;
                                uint _15709 = (_15452 >> 8u) & 15u;
                                uint _15714 = (_15446 >> 8u) & 15u;
                                float _15746 = asfloat((_244 && (_245 && (_15273 && (_15275 && ((0u != _15700) && (sqrt(mad(_15668, _15649, mad(_15628, _15628, mad(_15601, _15601, _15604 ? 0.0f : _15607)))) < _15705)))))) ? 1065353216u : 0u);
                                float _15747 = _15457 * _15746;
                                float _15751 = ((_15457 == 0.0f) || (_15746 == 0.0f)) ? 0.0f : _15747;
                                float _15752 = asfloat((_244 && (_245 && (_15273 && (_15275 && ((0u != _15707) && (sqrt(mad(_15670, _15652, mad(_15630, _15630, mad(_15609, _15609, _15613 ? 0.0f : _15616)))) < _15705)))))) ? 1065353216u : 0u);
                                float _15753 = _15503 * _15752;
                                float _15757 = ((_15503 == 0.0f) || (_15752 == 0.0f)) ? 0.0f : _15753;
                                float _15758 = asfloat((_244 && (_245 && (_15273 && (_15275 && ((0u != _15714) && (sqrt(mad(_15696, _15683, mad(_15659, _15659, mad(_15645, _15645, _15642 ? 0.0f : _15646)))) < _15705)))))) ? 1065353216u : 0u);
                                float _15759 = _15508 * _15758;
                                float _15763 = ((_15508 == 0.0f) || (_15758 == 0.0f)) ? 0.0f : _15759;
                                float _15764 = asfloat((_244 && (_245 && (_15273 && (_15275 && ((0u != _15709) && (sqrt(mad(_15694, _15680, mad(_15655, _15655, mad(_15634, _15634, _15636 ? 0.0f : _15639)))) < _15705)))))) ? 1065353216u : 0u);
                                float _15767 = _15480 * _15764;
                                float _15771 = ((_15480 == 0.0f) || (_15764 == 0.0f)) ? 0.0f : _15767;
                                float _15772 = mad(_15480, _15764, _15751) + mad(_15508, _15758, _15757);
                                uint _16697;
                                uint _16699;
                                if (9.9999997473787516355514526367188e-05f < _15772)
                                {
                                    float _15774 = 1.0f / _15772;
                                    float _15776 = float(_15700 & 255u);
                                    float _15780 = float(_15450 & 255u);
                                    float _15782 = float(_15452 & 255u);
                                    float _15785 = 0.0039215688593685626983642578125f * _15780;
                                    float _15788 = (_15780 == 0.0f) ? 0.0f : _15785;
                                    float _15789 = _15774 * _15751;
                                    bool _15790 = _15774 == 0.0f;
                                    float _15793 = (_15790 || (_15751 == 0.0f)) ? 0.0f : _15789;
                                    float _15794 = _15774 * _15771;
                                    float _15797 = (_15790 || (_15771 == 0.0f)) ? 0.0f : _15794;
                                    float _15798 = _15774 * _15757;
                                    float _15801 = (_15790 || (_15757 == 0.0f)) ? 0.0f : _15798;
                                    float _15802 = _15774 * _15763;
                                    float _15805 = (_15790 || (_15763 == 0.0f)) ? 0.0f : _15802;
                                    float _15806 = _15788 * _15788;
                                    float _15808 = (_15788 == 0.0f) ? 0.0f : _15806;
                                    float _15809 = _15776 * _15793;
                                    bool _15811 = _15793 == 0.0f;
                                    float _15817 = float(_15448 & 255u);
                                    float _15818 = 0.0039215688593685626983642578125f * _15782;
                                    float _15820 = (_15782 == 0.0f) ? 0.0f : _15818;
                                    float _15822 = 0.0039215688593685626983642578125f * _15817;
                                    float _15824 = (_15817 == 0.0f) ? 0.0f : _15822;
                                    float _15826 = _15824 * _15824;
                                    float _15831 = float(_15446 & 255u);
                                    float _15832 = _15820 * _15820;
                                    float _15835 = _15808 * _15793;
                                    float _15839 = 1.0f + mad(float(_15714 & 255u), _15805, mad(float(_15707 & 255u), _15801, mad(float(_15709 & 255u), _15797, ((_15776 == 0.0f) || _15811) ? 0.0f : _15809)));
                                    float _15841 = 0.0039215688593685626983642578125f * _15831;
                                    float _15843 = (_15831 == 0.0f) ? 0.0f : _15841;
                                    uint _15846 = asuint(_15839) | asuint(_15126);
                                    float _15850 = ((_15846 & 2147483647u) == 0u) ? asfloat(_15846) : min(_15839, _15126);
                                    uint _15851 = asuint(_15850);
                                    float _15852 = _15843 * _15843;
                                    float _15863 = mad((_15843 == 0.0f) ? 0.0f : _15852, _15805, mad((_15824 == 0.0f) ? 0.0f : _15826, _15801, mad((_15820 == 0.0f) ? 0.0f : _15832, _15797, ((_15808 == 0.0f) || _15811) ? 0.0f : _15835)));
                                    float _15864 = 1.0f / ((((1065353216u | _15851) & 2147483647u) == 0u) ? asfloat(1065353216u & _15851) : max(1.0f, _15850));
                                    float _15866 = asfloat(_14947) - _15863;
                                    _16697 = asuint(mad(_15864, _15866, _15863));
                                    _16699 = _15851;
                                }
                                else
                                {
                                    _16697 = _14947;
                                    _16699 = 1065353216u;
                                }
                                _16698 = _16697;
                                _16700 = _16699;
                            }
                            _15871 = _16698;
                            _15872 = _16700;
                        }
                        float _15876 = 0.5f + asfloat(_15872);
                        uint _15877 = uint(_15876);
                        heap_rwtex2d(min(asuint(asfloat(_39.Load<uint>((_7790 >> 2u) * 4 + 0))), 999999u))[uint2(_251, _248)] = asfloat((((15u < _15877) ? 15u : _15877) << 8u) | uint(mad(255.0f, sqrt(asfloat(_15871)), 0.5f))).xxxx;
                    }
                    _16947 = _16946;
                }
                _16600 = _16947;
            }
            else
            {
                _16600 = _16935;
            }
            if (_16600)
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
