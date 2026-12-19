// The picture from one format to another, as it is (picture_copy.cpp). Compiled into picture_copy_cs.h by
//   fxc /nologo /T cs_5_0 /E main /O3 /Qstrip_reflect /Qstrip_debug /Vn kPictureCopyCs /Fh picture_copy_cs.h picture_copy.hlsl
Texture2D<float4> from : register(t0);
RWTexture2D<float4> to : register(u0);

[numthreads(8, 8, 1)]
void main(uint2 at : SV_DispatchThreadID) { to[at] = from[at]; }
