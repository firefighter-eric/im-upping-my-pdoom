// Reflection probe. Read the exact triangle, interpolated normal and steel
// surface from the same three indexed meshes as the photographed tower.
#include <metal_raytracing>
using namespace metal::raytracing;

#define TOWER_ARGS \
    primitive_acceleration_structure towerMain [[buffer(1)]], \
    primitive_acceleration_structure towerLeft [[buffer(2)]], \
    primitive_acceleration_structure towerRight [[buffer(3)]], \
    const device Vertex *towerV0 [[buffer(4)]], const device uint *towerI0 [[buffer(5)]], \
    const device Vertex *towerV1 [[buffer(6)]], const device uint *towerI1 [[buffer(7)]], \
    const device Vertex *towerV2 [[buffer(8)]], const device uint *towerI2 [[buffer(9)]]
#define TOWER_INPUTS towerMain,towerLeft,towerRight,towerV0,towerI0,towerV1,towerI1,towerV2,towerI2

struct TowerHit {
    float distance;
    uint primitive;
    float2 uv;
    int kind;
};
inline bool towerSphere(float3 eye,float3 d,float3 center,float radius) {
    float3 v=center-eye;
    float t=max(dot(v,d),0.f);
    float3 miss=v-t*d;
    return dot(miss,miss)<radius*radius;
}
inline void towerClosest(primitive_acceleration_structure scene,int kind,
                         float3 eye,float3 d,constant Cue &c,thread TowerHit &best) {
    if(kind!=0) {
        // Exact inverse of world() on the point and vector respectively.
        float side=kind==1?-1.f:1.f;
        float2 pin=float2(side*7.94f,23.45f);
        float angle=-side*.561f*c.ships[39].center.w;
        eye.xy=pin+spin(eye.xy-pin,angle);
        d.xy=spin(d.xy,angle);
        if(!towerSphere(eye,d,float3(side*7.94f,10.f,118.f),20.f))return;
    }
    ray query;
    query.origin=eye;
    query.direction=d;
    query.min_distance=.006f;
    query.max_distance=best.distance;
    intersector<triangle_data> tracer;
    tracer.assume_geometry_type(geometry_type::triangle);
    tracer.force_opacity(forced_opacity::opaque);
    auto hit=tracer.intersect(query,scene);
    if(hit.type==intersection_type::triangle && hit.distance<best.distance){
        best.distance=hit.distance;
        best.primitive=hit.primitive_id;
        best.uv=hit.triangle_barycentric_coord;
        best.kind=kind;
    }
}
inline float4 traceTower(float3 eye,float3 direction,constant Cue &c,
                         primitive_acceleration_structure towerMain,
                         primitive_acceleration_structure towerLeft,
                         primitive_acceleration_structure towerRight,
                         const device Vertex *towerV0,const device uint *towerI0,
                         const device Vertex *towerV1,const device uint *towerI1,
                         const device Vertex *towerV2,const device uint *towerI2) {
    float3 d=normalize(direction);
    // Conservative sphere includes the QD, tower, rails and fully open arms.
    if(!towerSphere(eye,d,float3(0,25,72),96.f))return float4(0);
    TowerHit hit={1.e6f,0u,float2(0),-1};
    towerClosest(towerMain,0,eye,d,c,hit);
    towerClosest(towerLeft,1,eye,d,c,hit);
    towerClosest(towerRight,2,eye,d,c,hit);
    if(hit.kind<0)return float4(0);
    const device Vertex *vertices=hit.kind==0?towerV0:(hit.kind==1?towerV1:towerV2);
    const device uint *indices=hit.kind==0?towerI0:(hit.kind==1?towerI1:towerI2);
    uint j=hit.primitive*3;
    Vertex a=vertices[indices[j]],b=vertices[indices[j+1]],p=vertices[indices[j+2]];
    float3 w=float3(1.f-hit.uv.x-hit.uv.y,hit.uv.x,hit.uv.y);
    float3 n=float3(a.n)*w.x+float3(b.n)*w.y+float3(p.n)*w.z;
    if(dot(n,n)<1.e-8f)n=cross(float3(b.p)-float3(a.p),float3(p.p)-float3(a.p));
    n=normalize(world(n,hit.kind,c,false));
    if(dot(n,d)>0)n=-n;
    float3 paint=max(float3(a.albedo)*w.x+float3(b.albedo)*w.y+float3(p.albedo)*w.z,.003f);
    float metal=saturate(a.metal),rough=clamp(a.rough,.26f,1.f);
    float3 pos=eye+d*hit.distance;
    float nl=saturate(dot(n,keyDir)),nv=saturate(-dot(n,d));
    // A short secondary ray attenuates sun behind trusses, QD and arms.
    float lit=1.f;
    if(nl>.001f){
        float3 origin=pos+n*.011f;
        TowerHit blocker={192.f,0u,float2(0),-1};
        towerClosest(towerMain,0,origin,keyDir,c,blocker);
        if(blocker.kind<0)towerClosest(towerLeft,1,origin,keyDir,c,blocker);
        if(blocker.kind<0)towerClosest(towerRight,2,origin,keyDir,c,blocker);
        if(blocker.kind>=0)lit=0.f;
    }
    float3 halfVector=keyDir-d;
    halfVector*=rsqrt(max(1.e-8f,dot(halfVector,halfVector)));
    float nh=saturate(dot(n,halfVector));
    float3 f0=mix(float3(.04f),paint,metal);
    float3 fresnel=mix(f0,float3(1),powr(1.f-saturate(-dot(d,halfVector)),5.f));
    float a2=sq(sq(rough)),k=sq(1.f+rough)*.125f;
    float distribution=a2/max(.000001f,PI16*sq(nh*nh*(a2-1.f)+1.f));
    float masking=.25f/((nv*(1.f-k)+k)*(nl*(1.f-k)+k));
    float3 sun=(paint*(1.f-metal)/PI16+fresnel*distribution*masking)*float3(3.82,3.01,2.18)*nl*lit;
    float3 r=reflect(d,n);
    float3 sky=mix(float3(.118,.093,.077),float3(.095,.195,.385),sm(-.18,.22,r.z));
    sky+=float3(.84,.68,.49)*bell((r.z-.045f)*(6.9f-rough*4.f));
    float3 ambient=paint*(1.f-metal)*(.735f+.265f*n.z)*float3(.245,.302,.395);
    ambient+=sky*mix(f0,max(f0,float3(sq(1.f-rough))),powr(1.f-nv,5.f))*(1.f-.29f*rough)*(.71f+.29f*lit);
    float3 rgb=mix(sun+ambient,horizon(d),1.f-exp(-.00025f*hit.distance));
    return float4(clamp(rgb,0.f,3.8f),hit.distance);
}
