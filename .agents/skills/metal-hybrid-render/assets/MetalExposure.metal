// Slow path only. Each invocation consumes an *independently rendered*
// sample, in chronological order, in one viewport's linear working space.
// The scratch target holds an FP32 sum. Bind final mean as buildGuides(0)
// with params.x = 1. Keep geometry guides separate from colour integration.
#include <metal_stdlib>
using namespace metal;
kernel void integrateExposure(constant uint2& pass [[buffer(0)]],
    texture2d<half,access::read> scene [[texture(0)]],
    texture2d<float,access::read_write> sum [[texture(1)]],
    texture2d<half,access::write> mean [[texture(2)]],
    uint2 p [[thread_position_in_grid]]) {
    if (p.x>=scene.get_width() || p.y>=scene.get_height()) return;
    float3 rgb=float3(scene.read(p).rgb);
    if (pass.x) rgb+=sum.read(p).rgb;
    if (pass.x+1==pass.y) mean.write(half4(half3(rgb/float(pass.y)),1.h),p);
    else sum.write(float4(rgb,1.f),p);
}
