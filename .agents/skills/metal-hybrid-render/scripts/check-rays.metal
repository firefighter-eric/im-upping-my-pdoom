// Appended to MetalVisibility.metal by the device probe.
using namespace metal;
kernel void checkRays(raytracing::instance_acceleration_structure scene [[buffer(0)]],
                      device uint *result [[buffer(1)]]) {
    float3 p(0), forward(0,0,1);
    auto hit = hybrid::trace(scene,p,forward,.001,6.);
    bool pass = hit.found && abs(hit.distance-2.)<.0001 &&
        hit.instance==0u && hit.triangle==0u && distance(hit.bary,float2(.25,.50))<.0001;
    pass = pass && !hybrid::trace(scene,p,forward,.001,1.,true).found;
    pass = pass && hybrid::trace(scene,p,forward,.001,3.,true).found;
    pass = pass && !hybrid::trace(scene,float3(3,0,0),forward,.001,3.).found;
    pass = pass && !hybrid::trace(scene,p,forward,.001,3.,false,2u).found;
    pass = pass && !hybrid::trace(scene,p,forward,2.1,3.).found;
    result[0] = pass;
    float2 axial = hybrid::coneInterval(p,forward,-.5,7.,1.,.25,hit.distance);
    float2 side = hybrid::coneInterval(float3(-4,0,2),float3(1,0,0),0.,8.,1.,.25,8.);
    float2 back = hybrid::coneInterval(float3(0,0,10),-forward,-.5,7.,1.,.25,20.);
    float2 miss = hybrid::coneInterval(float3(5,0,2),forward,0.,7.,1.,.25,20.);
    float2 cutoff = hybrid::coneInterval(float3(0,0,-2),forward,0.,7.,1.,.25,1.);
    float2 slant = hybrid::coneInterval(float3(1.5,0,0),forward,0.,6.,1.,.25,20.);
    float2 parallel = hybrid::coneInterval(p,normalize(float3(.25,0,1)),0.,6.,1.,.25,20.);
    result[1] = distance(axial,float2(0,2)) < .001 && distance(side,float2(2.5,5.5)) < .001 &&
        distance(back,float2(3,10.5)) < .001 && miss.y<=miss.x && cutoff.y<=cutoff.x &&
        distance(slant,float2(2,6)) < .001 && distance(parallel,float2(0,6*sqrt(1.0625))) < .001;
}
