// Companion to hybrid::History::bindOutputs(..., 4). Render targets 1–3
// are world normal / roughness, base reflectance / metal, previous-current
// unjittered pixel motion / reflected distance / positive view-space metres.
// Clear guide targets to zero. Inputs remain scene-linear and text-free.
#include <metal_stdlib>
using namespace metal;
kernel void buildGuides(texture2d<half,access::read> hdr [[texture(0)]],
 texture2d<half,access::read> normalRough [[texture(1)]],
 texture2d<half,access::read> baseMetal [[texture(2)]],
 texture2d<half,access::read> motionHitDepth [[texture(3)]],
 texture2d<half,access::write> color [[texture(4)]],
 texture2d<float,access::write> depth [[texture(5)]],
 texture2d<half,access::write> velocity [[texture(6)]],
 texture2d<half,access::write> normals [[texture(7)]],
 texture2d<half,access::write> rough [[texture(8)]],
 texture2d<half,access::write> diffuse [[texture(9)]],
 texture2d<half,access::write> specular [[texture(10)]],
 texture2d<half,access::write> hitLength [[texture(11)]],
 texture2d<half,access::write> reactive [[texture(12)]],
 texture2d<half,access::write> strength [[texture(13)]],
 constant float4& params [[buffer(0)]],uint2 p [[thread_position_in_grid]]){
 float3 radiance=clamp(float3(hdr.read(p).rgb)*params.x,0.f,240.f);
 float4 ng=float4(normalRough.read(p)),albedo=float4(baseMetal.read(p)),aux=float4(motionHitDepth.read(p));
 float cover=length(ng.xyz);
 bool valid=aux.w>.00001&&cover>.9;
 float3 normal=valid?ng.xyz/cover:float3(0,0,-1);
 float3 base=valid?max(0.,albedo.rgb):float3(1.);
 float metal=saturate(albedo.a);
 float2 motion=valid&&params.z==0.?clamp(aux.xy,-2048.,2048.):float2(0);
 float z=valid?min(1.,params.y/aux.w):0.;
 float bright=max(radiance.x,max(radiance.y,radiance.z));
 float fast=smoothstep(6.,48.,length(motion));
 float protect=valid?max(max(.14+.22*metal,fast),smoothstep(1.12,2.4,bright)):1.;
 protect=max(protect,params.w);
 color.write(half4(half3(radiance),1.h),p);
 depth.write(float4(z),p);
 velocity.write(half4(half2(motion),0.h,0.h),p);
 normals.write(half4(half3(normal),1.h),p);
 rough.write(half4(valid?clamp(ng.w,.04,1.):1.),p);
 diffuse.write(half4(half3(base*(1.-metal)),1.h),p);
 specular.write(half4(half3(valid?mix(float3(.043),base,metal):float3(0)),1.h),p);
 hitLength.write(half4(valid?min(60000.,max(.00001,aux.z)):60000.),p);
 reactive.write(half4(protect),p);strength.write(half4(1.-protect),p);
}
