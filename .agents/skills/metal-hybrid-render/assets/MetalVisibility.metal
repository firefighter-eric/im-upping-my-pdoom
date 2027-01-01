// Shared geometric queries extracted from the studio lighting and jet passes.
// Use world-space unit directions for opaque geometry. Convert both the ray
// and the hit distance to the same local units before clipping the volume.
#include <metal_stdlib>
#include <metal_raytracing>
namespace hybrid {
using namespace metal;
using namespace metal::raytracing;

struct Hit {
    bool found;
    float distance;
    uint instance, triangle;
    float2 bary;
};

// For shadow rays only the found flag matters. A closest hit also carries
// the instanced draw id, primitive and the two non-origin barycentric weights.
inline Hit trace(instance_acceleration_structure scene, float3 origin, float3 direction,
                 float tMin, float tMax, bool anyHit = false, uint mask = 255u) {
    Hit miss = {false, tMax, 0u, 0u, float2(0)};
    if (tMax <= tMin || tMin < 0.) return miss;
    ray r;
    r.origin = origin; r.direction = direction;
    r.min_distance = tMin; r.max_distance = tMax;
    intersector<triangle_data, instancing> q;
    q.assume_geometry_type(geometry_type::triangle);
    q.force_opacity(forced_opacity::opaque);
    q.accept_any_intersection(anyHit);
    auto hit = q.intersect(r, scene, mask);
    if (hit.type != intersection_type::triangle) return miss;
    return {true, hit.distance, hit.instance_id, hit.primitive_id, hit.triangle_barycentric_coord};
}

inline void positiveHalfSpace(float p, float d, thread float &lo, thread float &hi) {
    if (abs(d) < 1.e-7) {
        if (p < 0.) hi = -1.;
        return;
    }
    float t = -p / d;
    if (d > 0.) lo = max(lo,t);
    else hi = min(hi,t);
}

// Truncated, expanding cone around local +Z. z=0 is the lip. The start
// plane may be inside the nozzle. tMax is the distance to the first blocker,
// measured along the same ray, not linear camera-Z. hi <= lo means no gas.
inline float2 coneInterval(float3 p, float3 d, float zMin, float zMax,
                           float radius, float slope, float tMax) {
    constexpr float2 empty(1.,0.);
    if (zMin >= zMax || slope < 0. || radius + slope*zMin <= 0. || tMax <= 0.)
        return empty;
    float lo = 0., hi = tMax;
    positiveHalfSpace(p.z-zMin, d.z,lo,hi);
    positiveHalfSpace(zMax-p.z,-d.z,lo,hi);
    if (hi <= lo) return empty;
    // Shift to the slab entrance to avoid subtracting two large distances
    // for a small nozzle far from the camera.
    p += lo*d;
    float far = hi - lo, near = 0.;
    float r = radius+slope*p.z, k = slope*d.z;
    float a = dot(d.xy,d.xy)-k*k;
    float b = dot(p.xy,d.xy)-r*k;
    float c = dot(p.xy,p.xy)-r*r;
    float delta = b*b-a*c;
    if (abs(a) < 1.e-7) {
        positiveHalfSpace(-c,-2.*b,near,far);
    } else if (delta <= 0.) {
        if (a > 0.) return empty;
    } else {
        float q = -b-copysign(sqrt(delta),b);
        float x = q/a, y = c/q;
        float t0 = min(x,y), t1 = max(x,y);
        if (a > 0.) {near = max(near,t0); far = min(far,t1);}
        else if (d.z > 0.) near = max(near,t1);
        else far = min(far,t0);
    }
    return far > near ? float2(lo+near,lo+far) : empty;
}
} // namespace hybrid
