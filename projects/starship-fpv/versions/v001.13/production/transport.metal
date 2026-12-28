// Shared light transport and participating media from the v001.11 tracer.
constant float3 sunPower=float3(3.82f,3.01f,2.18f);

uint scrambleSeed(uint x) {
    x^=x>>16; x*=0x7feb352du;
    x^=x>>15; x*=0x846ca68bu;
    return x^(x>>16);
}
float draw01(thread uint &rng) {
    rng+=0x9e3779b9u;
    return float(scrambleSeed(rng)>>8)*5.960464477539063e-8f;
}
float2 disk(float2 u) {
    float a=u.y*(2*M_PI_F);
    return sqrt(u.x)*float2(cos(a),sin(a));
}
float3 worldToLayer(float3 v, Layer m) {
    return float3(dot(v,m.tangent),dot(v,cross(m.n,m.tangent)),dot(v,m.n));
}
float3 layerToWorld(float3 v, Layer m) {
    return m.tangent*v.x+cross(m.n,m.tangent)*v.y+m.n*v.z;
}
float smith(Layer m,float3 v) {
    float2 q=float2(m.ax,m.ay)*v.xy;
    return 2.f*v.z/max(1.e-6f,v.z+sqrt(v.z*v.z+dot(q,q)));
}
float3 schlick(float3 f0,float mu) {
    float x=1.f-saturate(mu);
    return mix(f0,float3(1.f),x*sq(sq(x)));
}
float3 directionalLight(Layer m,float3 view,float3 sun) {
    float3 v=worldToLayer(view,m), l=worldToLayer(sun,m);
    if(v.z<=0 || l.z<=0 || dot(sun,m.ng)<=0)return 0.f;
    float3 h=normalize(l+v);
    float3 f=schlick(m.f0,dot(v,h));
    float h2=sq(h.x/m.ax)+sq(h.y/m.ay)+sq(h.z);
    float d=1.f/(M_PI_F*m.ax*m.ay*h2*h2);
    return sunPower*(m.diffuse*(1.f-f)*l.z/M_PI_F+
                     f*d*smith(m,v)*smith(m,l)/max(1.e-5f,4.f*v.z));
}
float3 sunAt(float2 u) {
    float3 x=normalize(cross(keyDir,float3(0,0,1)));
    float2 xy=disk(u)*.00465f;
    return normalize(keyDir+x*xy.x+cross(keyDir,x)*xy.y);
}
float3 originAt(SurfacePoint v,Layer m){
    // mm-scale offsets for close layers; distant terrain has less precision.
    return v.pos+m.ng*(v.kind>=6?.0011f:.0025f);
}
#define AIR_PARAMS Grid field,Grid light,Grid cells,Grid cirrus,Grid cirrusLight
#define AIR_INPUTS field,light,cells,cirrus,cirrusLight
float3 illuminate(SurfacePoint p,Layer m,float3 view,float2 uv,constant Cue &c,AIR_PARAMS,SCENE_PARAMS) {
    float3 sun=sunAt(uv);
    if(dot(sun,m.n)<=0 || dot(sun,m.ng)<=0)return 0.f;
    if(occludedScene(originAt(p,m),sun,.00055f,20000.f,SCENE_INPUTS))return 0.f;
    // A sun sample must clear the two participating media as well.
    float t=1.f-steam(p.pos,sun,20000.f,field,light,cells,c,uv.x,false,2.8f).w;
    t*=1.f-steam(p.pos,sun,20000.f,cirrus,cirrusLight,cells,c,uv.y,true,2.5f).w;
    return t*directionalLight(m,view,sun);
}
// A sampled emitter over the lit nozzle footprint adds local spill to
// the engine bells, skirt, pad and tower. Trace blockers on the same TLAS.
float3 engineLight(SurfacePoint p,Layer m,float3 view,float2 u,constant Cue &c,SCENE_PARAMS) {
    constant Exposure &e=c.ships[int(c.focus.z)];
    float gate=sm(90,124,c.right.w)*e.fx.w*sm(.08f,3.f,e.fx.y);
    if(gate<.001f)return 0;
    float3 delta=e.base.xyz-p.pos;
    float range2=dot(delta,delta);
    if(range2>sq(83.f))return 0;
    float ring=returnRing(e);
    bool liftoff=e.axis.w==1.f;
    float2 spot=disk(u)*(liftoff?4.78f:mix(1.47f,3.06f,ring));
    float3 light=delta+rotateBody(e.orient,float3(spot,liftoff?-3.1f:-2.f));
    float distance=length(light);
    float3 l=light/max(.001f,distance);
    if(dot(m.n,l)<=0.f || dot(m.ng,l)<=0.f)return 0;
    float power=(liftoff?128.f:43.f+29.f*ring)*gate*sm(sq(83.f),sq(52.f),range2)/(sq(distance)+4.f);
    if(occludedScene(originAt(p,m),l,.001f,distance-.004f,SCENE_INPUTS))return 0.f;
    float nearBells=sm(12.f,4.35f,sqrt(range2));
    float3 emitter=mix(plumeTemperature(e),float3(.41f,.58f,1.26f),nearBells);
    float3 flux=power*(1.f+.94f*nearBells)*emitter*directionalLight(m,view,l)/sunPower;
    return flux/(1.f+flux*.39f);
}
// Integrate the existing volumetric source functions along the actual path
// segment, stopping at the nearest surface. Exhaust radiance can now arrive
// through a reflected path as well as directly along the camera ray.
float4 segment(float3 eye,float3 ray,float farZ,constant Cue &c,float jitter,uint visibility,AIR_PARAMS) {
    float4 air=steam(eye,ray,farZ,field,light,cells,c,jitter,false);
    float4 cloud=steam(eye,ray,farZ,cirrus,cirrusLight,cells,c,jitter,true);
    float4 wisps=slipstream(eye,ray,farZ,c,cells,jitter);
    float4 deck=seaLayer(eye,ray,farZ,c.right.w,cells,jitter);
    float4 wash=groundWash(eye,ray,farZ,c,cells,jitter);
    float jetAlpha=0;
    float3 fire=0;
    for(int i=(visibility&2u)?0:int(c.focus.z);i<int(c.focus.w);i++){
        constant Exposure &e=c.ships[i];
        float3 delta=e.base.xyz-eye;
        float z=dot(delta,ray),extent=e.fx.y*1.48f+e.fx.z*3+4;
        if(z< -extent || z>farZ+extent || dot(delta,delta)-z*z>sq(extent))continue;
        float coverage=sm(86,345,e.base.z);
        float power=1.f-air.w*mix(.97f,.29f,coverage);
        float3 flame=jets(eye,ray,farZ,e,cells,c.right.w);
        if(i==int(c.focus.z)){
            float4 gas=hotGas(eye,ray,farZ,e,cells,c.right.w,jitter);
            jetAlpha=gas.w;
            float fieldMix=sm(92,149,c.right.w)*sm(.1f,4.f,e.fx.y);
            flame*=1.f-fieldMix*(e.axis.w==1.f?.888f:.66f);
            flame+=nozzleCones(eye,ray,farZ,e,cells,c.right.w);
            flame=gas.rgb+flame*(1.f-.48f*gas.w);
            // A bright nozzle can sit in front of a much more distant bank
            // of smoke. Only integrate extinction up to the luminous column.
            if(c.right.w>90.f && max(flame.x,max(flame.y,flame.z))>.00001f){
                float ca=dot(ray,e.axis.xyz);
                float s=clamp((dot(delta,e.axis.xyz)-ca*z)/max(.001f,1.f-ca*ca),0.f,e.fx.y);
                float toJet=clamp(z-ca*s,0.f,farZ);
                float trans=1.f;
                if(air.w>.001f)trans-=steam(eye,ray,toJet,field,light,cells,c,jitter,false).w;
                if(cloud.w>.001f)trans*=1.f-steam(eye,ray,toJet,cirrus,cirrusLight,cells,c,jitter,true).w;
                power=mix(power,trans,sm(90,145,c.right.w));
            }
            jetAlpha*=power;
        }
        fire+=flame*power;
    }
    float3 ambient=over(wash,over(air,cloud.xyz));
    // Looking down, the sheet lies in front of the pad. Looking up, it
    // sits behind the launch field. Keep the local gases in the foreground.
    float3 skyward=over(wash,over(air,over(deck,cloud.xyz)));
    float3 volume=mix(skyward,over(deck,ambient),sm(600.f,836.f,eye.z));
    float trans=(1.f-air.w)*(1.f-cloud.w)*(1.f-deck.w)*(1.f-wash.w);
    return float4(over(wisps,volume*(1.f-jetAlpha)+fire),trans*(1.f-jetAlpha)*(1.f-wisps.w));
}
// A short single-scattering integral along the camera ray. The solar disk
// can be shadowed by the grid fins and trusswork within this layer of mist.
// Sample depth once per lens/time stratum to avoid a screen-space light fan.
float3 sunShaft(float3 eye,float3 d,float stop,float t,float2 disc,Grid cells,SCENE_PARAMS){
    float mu=dot(d,keyDir);
    if(mu<.87f || stop<1.f)return 0;
    float range=min(stop,185.f);
    float3 p=eye+d*(t*range);
    float dust=(.42f+.58f*sm(640,82,p.z))*(1.f+.68f*curl(cells,p*.049f));
    float3 sun=sunAt(disc);
    if(occludedScene(p,sun,.002f,320.f,SCENE_INPUTS))return 0;
    float phase=sm(.87f,.977f,mu)/powr(1.f+37.f*(1.f-mu),1.25f);
    return float3(1.f,.737f,.439f)*dust*phase*range*.00152f;
}
float3 environmentAlong(float3 org,float3 d,bool camera){
    float3 radiance=background(org,d);
    // Explicit solar sampling accounts for the disk, leave the sky aureole.
    if(!camera)radiance-=float3(1,.76,.42)*sm(.99993,.99998,dot(d,keyDir))*16;
    return max(radiance,0.f);
}
float4 distanceAir(SurfacePoint p,float lengthM,float3 d,float3 org) {
    float k=p.albedo.z<0?.00063f:(p.kind>=6?.000082f:p.kind==4?.00025f:.000146f);
    float t=exp(-k*lengthM);
    float fade=1.f;
    if(p.kind==4){
        float2 q=p.pos.xy-float2(-3846.847,-1263.34);
        float2 edge=float2(dot(q,float2(.8021,.5972)),dot(q,float2(.5972,-.8021)));
        float2 dist=min(edge,float2(5440,2688)-edge);
        fade=sm(15,405,min(dist.x,dist.y));
    }
    float3 rgb=(1.f-t)*horizon(d);
    if(fade<1.f)rgb=mix(seaHaze(org,d),rgb,fade);
    return float4(rgb,t*fade);
}

