// Single-centre exposure, adapted from the Starship FPV velocity shutter.
// settings.xy = raster shift (+right, +down, pixels). z = shutter fraction
// of ONE output frame, w = reset. Motion = previous minus current pixels,
// excluding jitter. Depth = reversed Z, 0 background. All images are 1:1.
// Use on scene-linear light AFTER reconstruction and BEFORE type / grade.
#include <metal_stdlib>
using namespace metal;
kernel void motionShutter(constant float4& settings [[buffer(0)]],
        texture2d<half,access::sample> hdr [[texture(0)]],
        texture2d<half,access::sample> motion [[texture(1)]],
        texture2d<float,access::sample> depth [[texture(2)]],
        texture2d<half,access::write> dst [[texture(3)]],uint2 p [[thread_position_in_grid]]){
    if (p.x>=dst.get_width() || p.y>=dst.get_height()) return;
    if (settings.w>.5f || settings.z<=0.f) { dst.write(hdr.read(p),p); return; }
    constexpr sampler volumeClamp(coord::normalized,address::clamp_to_edge,filter::linear);
    constexpr sampler point(coord::normalized,address::clamp_to_edge,filter::nearest);
    float2 size=float2(dst.get_width(),dst.get_height());
    float2 uv=(float2(p)+.5f)/size;
    float2 q=uv+settings.xy/size;
    float z=depth.sample(point,q).r;
    float2 m=float2(motion.sample(point,q).xy);
    // Dilation by the nearest foreground *velocity*, never by its colour.
    // This lets a thin foreground edge sweep over its background.
    float front=z;
    float2 lead=m;
    if(z<.009f && (z<.001f || length(m)>1.55f)){
        for(int i=0;i<4;i++){
            float2 offset=i<2 ? float2(i?1.55f:-1.55f,0) : float2(0,i==2?1.55f:-1.55f);
            float2 tap=q+offset/size;
            float zd=depth.sample(point,tap).r;
            if(zd>front*1.26f && zd>.00060f){
                front=zd;
                lead=float2(motion.sample(point,tap).xy);
            }
        }
    }
    bool edge=front>z;
    float2 vel=lead/size;
    float len=length(vel*size);
    float3 base=float3(hdr.sample(volumeClamp,uv).rgb);
    float3 rgb=base;
    float reach=smoothstep(.00054f,.0019f,z);
    float3 detail=0;
    float dark=1.f-smoothstep(.055f,.27f,dot(base,float3(.2126f,.7152f,.0722f)));
    if(reach>0.f){
        float2 d=1.54f/size;
        float3 band=.25f*float3(hdr.sample(volumeClamp,uv+float2(d.x,0)).rgb+
             hdr.sample(volumeClamp,uv-float2(d.x,0)).rgb+
             hdr.sample(volumeClamp,uv+float2(0,d.y)).rgb+
             hdr.sample(volumeClamp,uv-float2(0,d.y)).rgb);
        float3 cap=.23f*base+.003f;
        detail=clamp(base-band,-cap,cap)*mix(.10f,.34f,dark)*reach;
    }
    float weight=1;
    if(len>1.2f){
        // At most 25 colour taps. Limit reach at cuts and very large velocities.
        int n=min(12,int(ceil(len*.21f)));
        float2 delta=vel*(clamp(settings.z,0.f,1.f)/float(2*n+1))*min(1.f,96.f/len);
        for(int i=-n;i<=n;i++){
            if(i==0)continue;
            float2 dt=float(i)*delta;
            float other=depth.sample(point,q+dt).r;
            float2 dm=float2(motion.sample(point,q+dt).xy)-lead;
            float agreement=1.f-smoothstep(1.f+.12f*len,3.f+.22f*len,length(dm));
            float swept=smoothstep(.54f,.85f,other/max(front,1.e-7f));
            float3 tap=float3(hdr.sample(volumeClamp,uv+dt).rgb);
            if(edge){
                rgb+=mix(base,tap,swept*agreement);
                weight+=1.f;
            }else{
                float w=(1.f-smoothstep(1.13f,1.44f,other/max(z,1.e-7f)))*mix(.85f,agreement,swept);
                rgb+=tap*w;
                weight+=w;
            }
        }
    }
    float3 resolved=max(rgb/weight+detail/(1.f+.048f*len),0.f);
    dst.write(half4(half3(resolved),1.h),p);
}
