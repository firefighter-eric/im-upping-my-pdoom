// One hardware traversal covers the coast, tower, moving chopsticks, camera
// bank and all active exposures. Mesh addresses mirror SceneAS::MeshAddress.
#include <metal_raytracing>
using namespace metal::raytracing;
struct SceneMesh {
    const device Vertex *vertices;
    const device uint *indices;
    const device uchar2 *finish;
    uint kind, padding;
};
#define SCENE_ARGS instance_acceleration_structure flightScene [[buffer(2)]], constant SceneMesh *sceneTable [[buffer(3)]]
#define SCENE_PARAMS instance_acceleration_structure flightScene, constant SceneMesh *sceneTable, uint visibility
#define SCENE_INPUTS flightScene,sceneTable,visibility

struct Hit {
    float distance;
    uint instance;
    uint primitive;
    float2 uv;
};
struct SurfacePoint {
    float3 n, ng, albedo, pos, local;
    float metal, rough;
    int kind, family;
    float3 tile;
};

inline bool intersectScene(float3 origin,float3 direction,float minT,float maxT,
                           SCENE_PARAMS,thread Hit &hit) {
    if(maxT<=minT)return false;
    ray r;
    r.origin=origin; r.direction=direction;
    r.min_distance=minT; r.max_distance=maxT;
    intersector<triangle_data,instancing> tracer;
    tracer.assume_geometry_type(geometry_type::triangle);
    tracer.force_opacity(forced_opacity::opaque);
    auto q=tracer.intersect(r,flightScene,visibility);
    if(q.type!=intersection_type::triangle)return false;
    hit.distance=q.distance;
    hit.instance=q.instance_id;
    hit.primitive=q.primitive_id;
    hit.uv=q.triangle_barycentric_coord;
    return true;
}
inline bool occludedScene(float3 origin,float3 direction,float minT,float maxT,SCENE_PARAMS) {
    if(maxT<=minT)return false;
    ray r;
    r.origin=origin; r.direction=direction;
    r.min_distance=minT; r.max_distance=maxT;
    intersector<triangle_data,instancing> tracer;
    tracer.assume_geometry_type(geometry_type::triangle);
    tracer.force_opacity(forced_opacity::opaque);
    tracer.accept_any_intersection(true);
    auto q=tracer.intersect(r,flightScene,visibility);
    return q.type==intersection_type::triangle;
}

// Per-vertex decoding matches project() before barycentric interpolation.
// Interior faces with mixed winding are left intact for the integrator to
// face-forward independently against the current (possibly bounced) ray.
inline bool tileFace(int family){return family>=10 && family<202;}
inline float3 sceneTile(int family) {
    if(!tileFace(family))return float3(0);
    int key=family-10;
    float angle=(float(key%6)+.5f)*(M_PI_F/3.f);
    return float3(cos(angle),sin(angle),float(key/6)/31.f-.5f);
}
inline void decodeHit(Hit hit,constant Cue &c,SCENE_PARAMS,thread SurfacePoint &v) {
    // Instance IDs are cue positions, not BLAS IDs. Multiple exposures
    // reuse the same model but each retains its own transform and plume.
    uint mesh=hit.instance;
    if(hit.instance>=7u) {
        uint actor=hit.instance-7u;
        mesh=4u+uint(c.ships[actor].axis.w);
        v.kind=6+int(actor);
    } else if(hit.instance>=5u) {
        mesh=hit.instance-4u;
        v.kind=-int(mesh);
    } else v.kind=int(sceneTable[mesh].kind);
    constant SceneMesh &m=sceneTable[mesh];
    uint first=3*hit.primitive;
    uint i0=m.indices[first],i1=m.indices[first+1],i2=m.indices[first+2];
    Vertex a=m.vertices[i0],b=m.vertices[i1],d=m.vertices[i2];
    float3 w=float3(1.f-hit.uv.x-hit.uv.y,hit.uv.x,hit.uv.y);
    v.local=float3(a.p)*w.x+float3(b.p)*w.y+float3(d.p)*w.z;
    v.pos=world(v.local,v.kind,c,true);
    // Cross local edges before transforming. Subtracting world coordinates
    // would lose the small bevels at high altitude. All scales are uniform.
    float3 ng=cross(float3(b.p)-float3(a.p),float3(d.p)-float3(a.p));
    float3 n=float3(a.n)*w.x+float3(b.n)*w.y+float3(d.n)*w.z;
    if(dot(ng,ng)<1.e-28f)ng=dot(n,n)>1.e-12f?n:float3(0,0,1);
    if(dot(n,n)<1.e-12f)n=ng;
    v.ng=normalize(world(ng,v.kind,c,false));
    v.n=normalize(world(n,v.kind,c,false));
    v.kind=abs(v.kind);
    v.albedo=float3(a.albedo)*w.x+float3(b.albedo)*w.y+float3(d.albedo)*w.z;
    v.metal=a.metal;
    v.rough=a.rough;
    int f0=int(m.finish[i0].x),f1=int(m.finish[i1].x),f2=int(m.finish[i2].x);
    v.tile=sceneTile(f0)*w.x+sceneTile(f1)*w.y+sceneTile(f2)*w.z;
    v.family=tileFace(f0)?4:f0;
}
