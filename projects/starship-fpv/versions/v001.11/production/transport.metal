// Surface path integral with next-event estimation of the finite solar disc.
// All intersection queries, including shadow rays, use the same scene TLAS.
constant int pathCount=3;
constant int pixelSamples=4;
constant int timeSamples=SHUTTER_STEPS;
constant int exposureRays=pixelSamples*timeSamples;
constant int maxVertices=4;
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
    float t=1.f-steam(p.pos,sun,20000.f,field,light,cells,c,uv.x,false).w;
    t*=1.f-steam(p.pos,sun,20000.f,cirrus,cirrusLight,cells,c,uv.y,true).w;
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
// Sample the anisotropic GGX distribution of visible normals in a stretched
// tangent frame. G1(view) and the projected microfacet density cancel in f/pdf.
float3 scatter(Layer m,float3 view,float3 u,thread float3 &outgoing){
    float3 v=worldToLayer(view,m);
    if(v.z<=.00001f)return 0;
    float3 fresnel=schlick(m.f0,v.z);
    float spec=max(.001f,dot(fresnel,float3(.30,.59,.11)));
    float diff=max(0.f,dot((1.f-fresnel)*m.diffuse,float3(.30,.59,.11)));
    float prob=clamp(spec/(spec+diff),.09f,.985f);
    float2 xy=disk(u.xy);
    if(u.z>=prob) {
        float3 l=float3(xy,sqrt(max(0.f,1.f-u.x)));
        outgoing=layerToWorld(l,m);
        if(dot(outgoing,m.ng)<=0)return 0;
        float3 f=schlick(m.f0,dot(v,normalize(l+v)));
        return (1.f-f)*m.diffuse/(1.f-prob);
    }
    float3 vh=normalize(v*float3(m.ax,m.ay,1));
    float3 t=dot(vh.xy,vh.xy)>1.e-8f?normalize(float3(-vh.y,vh.x,0)):float3(1,0,0);
    float3 b=cross(vh,t);
    xy.y=mix(sqrt(max(0.f,1.f-sq(xy.x))),xy.y,.5f+.5f*vh.z);
    float3 nh=xy.x*t+xy.y*b+sqrt(max(0.f,1.f-dot(xy,xy)))*vh;
    float3 h=normalize(float3(m.ax*nh.x,m.ay*nh.y,max(.00001f,nh.z)));
    float3 l=reflect(-v,h);
    outgoing=layerToWorld(l,m);
    if(l.z<=0 || dot(outgoing,m.ng)<=0)return 0;
    return schlick(m.f0,dot(v,h))*smith(m,l)/prob;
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

kernel void tracePaths(constant Cue &c [[buffer(0)]], constant int &j [[buffer(1)]],
    SCENE_ARGS, texture2d<float> land [[texture(0)]],
    Grid field [[texture(1)]],Grid light [[texture(2)]],Grid cells [[texture(3)]],
    Grid cirrus [[texture(4)]],Grid cirrusLight [[texture(5)]],
    texture2d<half,access::read_write> direct [[texture(6)]],
    texture2d<half,access::read_write> indirect [[texture(7)]],
    texture2d<half,access::write> guide [[texture(8)]],
    texture2d<half,access::read_write> tint [[texture(9)]],uint2 px [[thread_position_in_grid]]) {
    float4 raw=0,bounce=0,pigment=0;
    float4 guideData=float4(0);
    uint seed0=scrambleSeed(px.x+px.y*direct.get_width()+0x72bda551u);
    for(int aa=0;aa<pixelSamples;aa++) {
        uint seed=seed0;
        int rayId=j+aa*timeSamples;
        uint rng=seed^scrambleSeed(uint(rayId)+12351u);
        // Stratify the wide-shot dissolve over all primary samples.
        // Apply the same selection to the whole light path, including plumes.
        float threshold=(float((rayId*11)%exposureRays)+.5f)/float(exposureRays);
        uint visibility=c.focus.x>threshold?3u:1u;
        float2 size=float2(direct.get_width(),direct.get_height());
        // Four rotated subpixel positions per time slice. Decouple position from
        // motion to stop sub-pixel welds and collars aliasing into dotted lines.
        float2 aperture=fract(float2(.375f,.125f)+float2(float((aa*2+aa/2)%4),float(aa))*.25f+float2(.231f,.373f)*float(j));
        float2 q=((float2(px)+aperture)/size-.5f)*float2(2*aspect,-2)*c.eye.w;
        float3 ray=normalize(c.dir.xyz+c.right.xyz*(q.x+c.dir.w)+c.up.xyz*(q.y+c.up.w));
        float3 eye=c.eye.xyz;
        Hit first;
        bool hit=intersectScene(eye,ray,nearPlane,50000.f,SCENE_INPUTS,first);
        float4 bend=refractWake(eye,ray,hit?first.distance:50000.f,c,cells);
        if(bend.w>nearPlane){
            // Continue from the refractive pivot, keeping the ray parameter
            // relative to the eye for hit depth, texture LOD and attenuation.
            float3 outgoing=normalize(ray+bend.xyz);
            eye+=bend.w*(ray-outgoing);
            ray=outgoing;
            hit=intersectScene(eye,ray,bend.w,50000.f,SCENE_INPUTS,first);
        }
        // One jittered location in each depth stratum per pixel. Permute
        // them over the shutter so time and ray march phase stay independent.
        float airPhase=(float((rayId*23)%exposureRays)+draw01(rng))/float(exposureRays);
        float4 fog=segment(eye,ray,hit?first.distance:50000.f,c,airPhase,visibility,AIR_INPUTS);
        float3 base=fog.xyz, indirectSum=0;
        if(dot(ray,keyDir)>.87f && c.right.w>146.f){
            float stratum=(float(rayId*17%exposureRays)+draw01(rng))/float(exposureRays);
            float2 uv=fract(float2(.75487766f,.5698403f)*float(rayId)+float2(draw01(rng),draw01(rng)));
            base+=sunShaft(eye,ray,hit?first.distance:185.f,stratum,uv,cells,SCENE_INPUTS)*fog.w;
        }
        float coverage=0;
        if(!hit){
            base+=fog.w*environmentAlong(eye,ray,true);
        }else{
            SurfacePoint primary;
            decodeHit(first,c,SCENE_INPUTS,primary);
            Layer m=coating(primary,-ray,first.distance,c,land);
            float4 haze=distanceAir(primary,first.distance,ray,eye);
            float throughput=fog.w*haze.w;
            float2 offset=float2(draw01(seed),draw01(seed));
            float2 sunSample=fract(offset+float(rayId)*float2(.41421356f,.75487766f));
            float3 sun=illuminate(primary,m,-ray,sunSample,c,AIR_INPUTS,SCENE_INPUTS);
            float3 key=primary.kind>=6 ? sun/(1.f+sun/5.2f) : min(sun,3.8f);
            key+=engineLight(primary,m,-ray,sunSample.yx,c,SCENE_INPUTS);
            base+=fog.w*haze.xyz+key*throughput;
            if(primary.kind>=6) pigment+=float4(m.diffuse+m.f0+.017f,1.f);
            guideData=float4(m.n,log2(1+first.distance));
            coverage=1.f;
            int count=primary.kind>=6 ? pathCount : 1;
            float3 sum=0.f;
            float3 shift;
            shift.x=draw01(seed);shift.y=draw01(seed);shift.z=draw01(seed);
            for(int sample=0;sample<count;sample++){
                float sequence=float(sample*exposureRays+rayId);
                float3 u=fract(shift+sequence*float3(.754877666f,.569840296f,.414213562f));
                float3 origin=originAt(primary,m),d=float3(0);
                float3 beta=scatter(m,-ray,u,d);
                float3 radiance=0;
                float travelled=first.distance;
                for(int depth=1;depth<=maxVertices;depth++) {
                    if(max(max(beta.x,beta.y),beta.z)<.0001f)break;
                    Hit h;
                    bool found=intersectScene(origin,d,.00055f,50000.f,SCENE_INPUTS,h);
                    float4 medium=segment(origin,d,found?h.distance:50000.f,c,draw01(rng),visibility,AIR_INPUTS);
                    radiance+=beta*medium.xyz;
                    beta*=medium.w;
                    if(!found) {
                        radiance+=beta*environmentAlong(origin,d,false);
                        break;
                    }
                    SurfacePoint p;
                    decodeHit(h,c,SCENE_INPUTS,p);
                    float4 aerial=distanceAir(p,h.distance,d,origin);
                    radiance+=beta*aerial.xyz;
                    beta*=aerial.w;
                    travelled+=h.distance;
                    Layer layer=coating(p,-d,travelled,c,land);
                    float2 disc;
                    disc.x=draw01(rng);disc.y=draw01(rng);
                    radiance+=beta*illuminate(p,layer,-d,disc,c,AIR_INPUTS,SCENE_INPUTS);
                    radiance+=beta*engineLight(p,layer,-d,disc.yx,c,SCENE_INPUTS);
                    if(depth==maxVertices)break;
                    if(depth>=2) {
                        float survive=clamp(max(max(beta.x,beta.y),beta.z),.18f,.95f);
                        if(draw01(rng)>survive)break;
                        beta/=survive;
                    }
                    origin=originAt(p,layer);
                    float3 nudge;
                    nudge.x=draw01(rng);nudge.y=draw01(rng);nudge.z=draw01(rng);
                    float3 outgoing=float3(0);
                    beta*=scatter(layer,-d,nudge,outgoing);
                    d=outgoing;
                }
                // Suppress isolated, extremely bright paths from grazing interreflections.
                float peak=max(max(radiance.x,radiance.y),radiance.z);
                sum+=radiance*(5.f/max(5.f,peak));
            }
            indirectSum=throughput*(sum/float(count));
        }
        raw+=float4(base,coverage);
        bounce+=float4(indirectSum,coverage);
    }
    raw/=float(pixelSamples);
    bounce/=float(pixelSamples);
    pigment/=float(pixelSamples);
    if(j==timeSamples/2)guide.write(half4(guideData),px);
    if(j!=0){
        raw=mix(float4(direct.read(px)),raw,1.f/float(j+1));
        bounce=mix(float4(indirect.read(px)),bounce,1.f/float(j+1));
        pigment=mix(float4(tint.read(px)),pigment,1.f/float(j+1));
    }
    direct.write(half4(raw),px);
    indirect.write(half4(bounce),px);
    tint.write(half4(pigment),px);
}
// Two edge-aware à trous levels, applied only to the indirect component.
// No history reprojection, so there are no trails from prior film frames.
kernel void filterBounce(constant int &pass [[buffer(0)]], texture2d<half,access::read> source [[texture(0)]],
    texture2d<half,access::write> dst [[texture(1)]],texture2d<half,access::read> direct [[texture(2)]],
    texture2d<half,access::read> guide [[texture(3)]],
    texture2d<half,access::read> tint [[texture(4)]],uint2 px [[thread_position_in_grid]]) {
    float4 a=float4(source.read(px)), g=float4(guide.read(px));
    float4 target=float4(tint.read(px));
    float active=sm(.92f,.99f,target.a);
    float3 sum=a.rgb;
    float weights=1.f;
    if(a.w>.96f && g.w>0){
        for(int y=-2;y<=2;y++)for(int x=-2;x<=2;x++){
            if(!x&&!y)continue;
            int2 q=int2(px)+int2(x,y)*(pass+1);
            if(any(q<0) || q.x>=int(source.get_width()) || q.y>=int(source.get_height()))continue;
            float4 v=float4(source.read(uint2(q)));
            float4 gn=float4(guide.read(uint2(q)));
            // Demodulate reflected light so two adjacent tiles do not average
            // away their individual pigment. Tint follows all shutter rays.
            float4 other=float4(tint.read(uint2(q)));
            float3 ratio=clamp(target.rgb/max(other.rgb,.018f),.32f,3.1f);
            v.rgb*=mix(float3(1),ratio,active*sm(.92,.99,other.a)*.9f);
            float3 dn=g.xyz-gn.xyz;
            float3 diff=(v.xyz-a.xyz)/(.103f+a.xyz*.29f);
            float w=exp(-(.39f+.19f*active)*float(x*x+y*y)-(34.f+44.f*active)*dot(dn,dn)-900.f*sq(g.w-gn.w)
                        -(pass?.75f:.21f)*dot(diff,diff));
            w*=1.f-sm(.1f,.8f,abs(target.a-other.a));
            w*=sm(.9f,1.f,v.w);
            sum+=v.xyz*w;
            weights+=w;
        }
    }
    float3 rgb=sum/weights;
    if(pass)rgb+=float3(direct.read(px).xyz);
    dst.write(half4(half3(rgb),half(a.w)),px);
}
