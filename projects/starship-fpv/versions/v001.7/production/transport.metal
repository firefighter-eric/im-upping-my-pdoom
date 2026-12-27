// Surface path integral with next-event estimation of the finite solar disc.
// All intersection queries, including shadow rays, use the same scene TLAS.
constant int pathCount=3;
constant int pixelSamples=4;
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
float4 segment(float3 eye,float3 ray,float farZ,constant Cue &c,float jitter,AIR_PARAMS) {
    float4 air=steam(eye,ray,farZ,field,light,cells,c,jitter,false);
    float4 cloud=steam(eye,ray,farZ,cirrus,cirrusLight,cells,c,jitter,true);
    float3 fire=0;
    for(int i=0;i<int(c.focus.w);i++){
        constant Exposure &e=c.ships[i];
        float3 delta=e.base.xyz-eye;
        float z=dot(delta,ray),extent=e.fx.y*1.48f+e.fx.z*3+4;
        if(z< -extent || z>farZ+extent || dot(delta,delta)-z*z>sq(extent))continue;
        float coverage=sm(86,345,e.base.z);
        float power=1.f-air.w*mix(.97f,.29f,coverage);
        fire+=jets(eye,ray,farZ,e,cells,c.right.w)*power;
    }
    return float4(over(air,cloud.xyz)+fire,(1.f-air.w)*(1.f-cloud.w));
}
float3 environmentAlong(float3 org,float3 d,bool camera){
    float3 radiance=background(org,d);
    // Explicit solar sampling accounts for the disk, leave the sky aureole.
    if(!camera)radiance-=float3(1,.76,.42)*sm(.99993,.99998,dot(d,keyDir))*16;
    return max(radiance,0.f);
}
float4 distanceAir(SurfacePoint p,float lengthM,float3 d,float3 org) {
    float k=p.albedo.z<0?.00063f:(p.kind>=6?.000114f:.00025f);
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
    texture2d<half,access::write> guide [[texture(8)]],uint2 px [[thread_position_in_grid]]) {
    float4 raw=0,bounce=0;
    float4 guideData=float4(0);
    uint seed0=scrambleSeed(px.x+px.y*direct.get_width()+0x72bda551u);
    for(int aa=0;aa<pixelSamples;aa++) {
        uint seed=seed0;
        uint rng=seed^scrambleSeed(uint(j+aa*7)+12351u);
        float2 size=float2(direct.get_width(),direct.get_height());
        // Four rotated subpixel positions per time slice. Decouple position from
        // motion to stop sub-pixel welds and collars aliasing into dotted lines.
        float2 aperture=fract(float2(.375f,.125f)+float2(float((aa*2+aa/2)%4),float(aa))*.25f+float2(.231f,.373f)*float(j));
        float2 q=((float2(px)+aperture)/size-.5f)*float2(2*aspect,-2)*c.eye.w;
        float3 ray=normalize(c.dir.xyz+c.right.xyz*(q.x+c.dir.w)+c.up.xyz*(q.y+c.up.w));
        float3 eye=c.eye.xyz;
        Hit first;
        bool hit=intersectScene(eye,ray,nearPlane,50000.f,SCENE_INPUTS,first);
        float4 fog=segment(eye,ray,hit?first.distance:50000.f,c,draw01(rng),AIR_INPUTS);
        float3 base=fog.xyz, indirectSum=0;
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
            float2 sunSample=fract(offset+float(j+aa*7)*float2(.41421356f,.75487766f));
            float3 sun=illuminate(primary,m,-ray,sunSample,c,AIR_INPUTS,SCENE_INPUTS);
            base+=fog.w*haze.xyz+min(sun,3.8f)*throughput;
            guideData=float4(m.n,log2(1+first.distance));
            coverage=1.f;
            int count=primary.kind>=6 ? pathCount : 1;
            float3 sum=0.f;
            float3 shift;
            shift.x=draw01(seed);shift.y=draw01(seed);shift.z=draw01(seed);
            for(int sample=0;sample<count;sample++){
                float sequence=float((sample*pixelSamples+aa)*7+j);
                float3 u=fract(shift+sequence*float3(.754877666f,.569840296f,.414213562f));
                float3 origin=originAt(primary,m),d=float3(0);
                float3 beta=scatter(m,-ray,u,d);
                float3 radiance=0;
                float travelled=first.distance;
                for(int depth=1;depth<=maxVertices;depth++) {
                    if(max(max(beta.x,beta.y),beta.z)<.0001f)break;
                    Hit h;
                    bool found=intersectScene(origin,d,.00055f,50000.f,SCENE_INPUTS,h);
                    float4 medium=segment(origin,d,found?h.distance:50000.f,c,draw01(rng),AIR_INPUTS);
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
    if(j==3)guide.write(half4(guideData),px);
    if(j!=0){
        raw=mix(float4(direct.read(px)),raw,1.f/float(j+1));
        bounce=mix(float4(indirect.read(px)),bounce,1.f/float(j+1));
    }
    direct.write(half4(raw),px);
    indirect.write(half4(bounce),px);
}
// Two edge-aware à trous levels, applied only to the indirect component.
// No history reprojection, so there are no trails from prior film frames.
kernel void filterBounce(constant int &pass [[buffer(0)]], texture2d<half,access::read> source [[texture(0)]],
    texture2d<half,access::write> dst [[texture(1)]],texture2d<half,access::read> direct [[texture(2)]],
    texture2d<half,access::read> guide [[texture(3)]],uint2 px [[thread_position_in_grid]]) {
    float4 a=float4(source.read(px)), g=float4(guide.read(px));
    float3 sum=a.rgb;
    float weights=1.f;
    if(a.w>.96f && g.w>0){
        for(int y=-2;y<=2;y++)for(int x=-2;x<=2;x++){
            if(!x&&!y)continue;
            int2 q=int2(px)+int2(x,y)*(pass+1);
            if(any(q<0) || q.x>=int(source.get_width()) || q.y>=int(source.get_height()))continue;
            float4 v=float4(source.read(uint2(q)));
            float4 gn=float4(guide.read(uint2(q)));
            float3 dn=g.xyz-gn.xyz;
            float3 diff=(v.xyz-a.xyz)/(.103f+a.xyz*.29f);
            float w=exp(-.39f*float(x*x+y*y)-34.f*dot(dn,dn)-900.f*sq(g.w-gn.w)
                        -(pass?.75f:.21f)*dot(diff,diff));
            w*=sm(.9f,1.f,v.w);
            sum+=v.xyz*w;
            weights+=w;
        }
    }
    float3 rgb=sum/weights;
    if(pass)rgb+=float3(direct.read(px).xyz);
    dst.write(half4(half3(rgb),half(a.w)),px);
}
