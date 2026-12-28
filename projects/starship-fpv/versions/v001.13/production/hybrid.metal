// The hero is rasterized once. Only visibility, shadowing and selective
// secondary hits use Metal's scene intersector. All positions are metres.
struct SampleFrame { float2 jitter; uint index; uint reset; float2 size; float rate; uint padding; };
float2 projectUV(float3 delta,constant Cue &c) {
    float z=max(nearPlane,dot(delta,c.dir.xyz));
    float2 p=float2(dot(delta,c.right.xyz),dot(delta,c.up.xyz))/z;
    return .5f+(p-float2(c.dir.w,c.up.w))/(float2(2.f*aspect,-2.f)*c.eye.w);
}
float3 pixelRay(float2 uv,constant Cue &c){
    float2 q=(uv-.5f)*float2(2*aspect,-2)*c.eye.w;
    return normalize(c.dir.xyz+c.right.xyz*(q.x+c.dir.w)+c.up.xyz*(q.y+c.up.w));
}
// Keep a perspective varying live. With just position and primitive ID,
// this device returned the first two barycentrics still divided by clip W.
// Re-evaluate the metric clip interval in the fragment as well.
struct ClipVertex {float4 pos [[position]]; float viewDepth [[center_perspective]];};
vertex ClipVertex heroVertex(const device Vertex *v [[buffer(0)]],
                         constant Cue &c [[buffer(1)]],constant SampleFrame &s [[buffer(2)]],
                         uint id [[vertex_id]]) {
    float3 p=world(v[id].p,6+int(c.focus.z),c,true)-c.eye.xyz;
    float z=dot(p,c.dir.xyz);
    float2 q=float2(dot(p,c.right.xyz),dot(p,c.up.xyz))-z*float2(c.dir.w,c.up.w);
    q/=float2(aspect,1)*c.eye.w;
    q+=float2(-2,2)*s.jitter*z/s.size;
    return ClipVertex{float4(q,nearPlane,z),z};
}
fragment uint2 heroFragment(uint primitive [[primitive_id]],float3 b [[barycentric_coord]],ClipVertex frag [[stage_in]]) {
    if(frag.viewDepth<nearPlane || frag.viewDepth>50000.f)discard_fragment();
    uint2 w=uint2(round(saturate(b.yz)*65535.f));
    return uint2(primitive+1,w.x|(w.y<<16));
}
#define AIR_TEXTURES Grid field [[texture(1)]], Grid light [[texture(2)]], Grid cells [[texture(3)]], \
    Grid cirrus [[texture(4)]], Grid cirrusLight [[texture(5)]]
constant float farDistance=50000.f;
constexpr sampler wrapProbe(coord::normalized,s_address::repeat,t_address::clamp_to_edge,
                            filter::linear,mip_filter::linear);
typedef texture2d<half,access::sample> LightProbe;
float3 skySample(LightProbe probe,float3 d,float lod) {
    float2 uv=float2(atan2(d.y,d.x)*(.5f/M_PI_F)+.5f,acos(clamp(d.z,-1.f,1.f))/M_PI_F);
    return float3(probe.sample(wrapProbe,uv,level(lod)).rgb);
}
float3 diffuseSky(LightProbe probe,float3 n) {
    // Wide, energy-preserving quadrature. Addresses wrap in azimuth only.
    float3 east=normalize(cross(n,abs(n.z)>.88f?float3(1,0,0):float3(0,0,1)));
    float3 north=cross(east,n);
    float3 v=n*.69f;
    float lod=log2(float(probe.get_width())*.08f);
    return .28f*skySample(probe,n,lod)+.18f*(
        skySample(probe,v+east*.724f,lod)+skySample(probe,v-east*.724f,lod)+
        skySample(probe,v+north*.724f,lod)+skySample(probe,v-north*.724f,lod));
}
float3 specularSky(LightProbe probe,float3 d,float rough2) {
    float lod=log2(max(1.f,float(probe.get_width())*rough2*.50f));
    return skySample(probe,d,lod);
}
// Re-sample the sky, clouds, ground and site from the moving subject. Exclude
// the subject itself. Near-field and self reflections are traced separately.
kernel void lightProbe(constant Cue &c [[buffer(0)]], SCENE_ARGS,
    texture2d<float> land [[texture(0)]], AIR_TEXTURES,
    texture2d<half,access::write> out [[texture(6)]],uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f)/float2(out.get_width(),out.get_height());
    float a=(uv.x-.5f)*(2.f*M_PI_F),b=uv.y*M_PI_F;
    float3 d=float3(cos(a)*sin(b),sin(a)*sin(b),cos(b));
    constant Exposure &e=c.ships[int(c.focus.z)];
    float3 origin=e.center.xyz;
    Hit h;
    uint visibility=1u;
    bool found=intersectScene(origin,d,.1f,farDistance,SCENE_INPUTS,h);
    float3 L;
    float stop=found?h.distance:farDistance;
    if(found){
        SurfacePoint p;
        decodeHit(h,c,SCENE_INPUTS,p);
        Layer m=coating(p,-d,h.distance,c,land);
        float4 haze=distanceAir(p,h.distance,d,origin);
        float3 sun=directionalLight(m,-d,keyDir);
        float3 indirect=m.diffuse*float3(.34f,.39f,.50f)+m.f0*.38f;
        L=haze.rgb+haze.a*(indirect+min(sun,3.7f));
    }else L=environmentAlong(origin,d,false);
    float4 dust=steam(origin,d,stop,field,light,cells,c,.5f,false);
    float4 high=steam(origin,d,stop,cirrus,cirrusLight,cells,c,.5f,true);
    float4 deck=seaLayer(origin,d,stop,c.right.w,cells,.5f);
    L=over(high,L);
    L=mix(over(dust,over(deck,L)),over(deck,over(dust,L)),sm(600.f,836.f,origin.z));
    out.write(half4(half3(min(L,4.f)),1.h),px);
}
float3 biasedLobe(Layer m,float3 view,float2 r){
    // Sample the core of the visible GGX lobe. Filter its long tail with the
    // dynamic probe to avoid bright outliers in a single sample.
    float3 v=worldToLayer(view,m);
    float3 vh=normalize(v*float3(m.ax,m.ay,1.f));
    float3 t=dot(vh.xy,vh.xy)>1.e-8f?normalize(float3(-vh.y,vh.x,0)):float3(1,0,0);
    float3 b=cross(vh,t);
    float2 xy=disk(float2(r.x*.76f,r.y));
    xy.y=mix(sqrt(max(0.f,1.f-sq(xy.x))),xy.y,.5f+.5f*vh.z);
    float3 nh=xy.x*t+xy.y*b+sqrt(max(0.f,1.f-dot(xy,xy)))*vh;
    float3 h=normalize(float3(m.ax*nh.x,m.ay*nh.y,max(.00001f,nh.z)));
    return layerToWorld(reflect(-v,h),m);
}
float3 reflectedLight(SurfacePoint p,Layer m,float3 view,float2 r,float2 disc,
                      constant Cue &c,texture2d<float> land,LightProbe probe,SCENE_PARAMS,
                      thread float &hitDistance) {
    float rough2=sqrt(m.ax*m.ay);
    float3 rd=reflect(-view,m.n);
    float3 base=specularSky(probe,rd,rough2);
    if(p.kind!=4 && p.kind!=5 && rough2<.52f){
        float3 d=biasedLobe(m,view,r);
        if(dot(d,m.ng)<.001f)d=rd;
        Hit h;
        if(dot(d,m.ng)>0.f && intersectScene(originAt(p,m),d,.00065f,160.f,SCENE_INPUTS,h)) {
            SurfacePoint q;
            decodeHit(h,c,SCENE_INPUTS,q);
            Layer b=coating(q,-d,h.distance+distance(p.pos,c.eye.xyz),c,land);
            float3 sun=sunAt(disc);
            float3 direct=directionalLight(b,-d,sun);
            if(dot(direct,direct)>.000001f && occludedScene(originAt(q,b),sun,.0006f,1500.f,SCENE_INPUTS))
                direct=0;
            float3 room=b.diffuse*skySample(probe,b.n,4.4f)+
                b.f0*specularSky(probe,reflect(d,b.n),max(.135f,sqrt(b.ax*b.ay)));
            float3 local=min(direct,3.f)+room*.62f+
                engineLight(q,b,-d,r,c,SCENE_INPUTS);
            base=mix(local,base,sm(104.f,160.f,h.distance));
            hitDistance=h.distance;
        }
    }
    float nv=saturate(dot(view,m.n));
    float3 f=schlick(m.f0,nv);
    float grazing=nv/(nv+.36f*rough2);
    return min(base,4.f)*f*mix(.52f,1.f,grazing)*(1.f-.52f*rough2);
}

float2 interleavedSample(uint2 px,uint i) {
    float y=fract(52.982f*fract(dot(float2(px),float2(.06711056f,.00583715f))));
    uint r=scrambleSeed(px.x+px.y*7253u)>>8;
    return fract(float2(y,float(r)*5.960464477539063e-8f)+float(i)*float2(.7548776662f,.569840296f));
}
kernel void hybridLighting(constant Cue &c [[buffer(0)]],constant SampleFrame &s [[buffer(1)]],
    SCENE_ARGS,constant Cue &prev [[buffer(4)]],texture2d<float> land [[texture(0)]],
    AIR_TEXTURES,LightProbe probe [[texture(6)]],texture2d<uint,access::read> raster [[texture(7)]],
    depth2d<float,access::read> rasterDepth [[texture(8)]],
    texture2d<half,access::write> color [[texture(9)]],texture2d<float,access::write> depth [[texture(10)]],
    texture2d<half,access::write> velocity [[texture(11)]],texture2d<half,access::write> normals [[texture(12)]],
    texture2d<half,access::write> diffuse [[texture(13)]],texture2d<half,access::write> specular [[texture(14)]],
    texture2d<half,access::write> rough [[texture(15)]],texture2d<half,access::write> hitLength [[texture(16)]],
    texture2d<half,access::write> reactive [[texture(17)]],texture2d<half,access::write> clean [[texture(18)]],
    texture2d<half,access::write> directInfo [[texture(19)]],
    uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f+s.jitter)/s.size;
    float3 ray=pixelRay(uv,c);
    float3 eye=c.eye.xyz;
    float2 r=interleavedSample(px,s.index%128u);
    float2 disc=fract(r.yx+float2(.5963f,.1421f));
    uint visibility=c.focus.x>r.x ? 7u:5u;
    Hit first;
    uint2 fragmentInfo=raster.read(px).xy;
    bool onHero=fragmentInfo.x!=0;
    float maxT=onHero ? nearPlane/max(1e-8f,rasterDepth.read(px)*dot(ray,c.dir.xyz)) : farDistance;
    bool hit=intersectScene(eye,ray,nearPlane,maxT,flightScene,sceneTable,visibility&3u,first);
    if(!hit && onHero){
        first={maxT,7u+uint(c.focus.z),fragmentInfo.x-1u,
               float2(fragmentInfo.y&65535u,fragmentInfo.y>>16)/65535.f};
        hit=true;
    }
    float stop=hit?first.distance:farDistance;
    float4 bend=refractWake(eye,ray,stop,c,cells);
    if(bend.w>nearPlane){
        float3 outgoing=normalize(ray+bend.xyz);
        eye+=bend.w*(ray-outgoing);
        ray=outgoing;
        hit=intersectScene(eye,ray,bend.w,farDistance,SCENE_INPUTS,first);
        stop=hit?first.distance:farDistance;
    }
    float3 diffuseColor=1.f,specularColor=0.f;
    float3 normal=-ray;
    float gloss=1.f,dist=farDistance,depthZ=stop*dot(ray,c.dir.xyz);
    float3 previous=ray*stop+eye-prev.eye.xyz;
    float3 surface;
    float mask=0.f,skip=1.f;
    float3 unblockedSun=0;
    float occlusion=0;
    if(hit){
        SurfacePoint p;
        decodeHit(first,c,SCENE_INPUTS,p);
        Layer m=coating(p,-ray,stop,c,land);
        float4 haze=distanceAir(p,stop,ray,eye);
        // The tower's projected shadow moves across the TPS independently
        // of both the tower and the descending steel. Reprojecting it with
        // the receiver smears the truss. Resolve this visibility separately.
        bool projected=first.instance==7u+uint(c.focus.z) && p.pos.z<194.f;
        float3 sun=illuminate(p,m,-ray,disc,c,AIR_INPUTS,flightScene,sceneTable,projected?4u:visibility);
        float3 key=p.kind>=6 ? sun/(1.f+sun/5.2f) : min(sun,3.8f);
        if(projected){
            unblockedSun=key*haze.w;
            occlusion=1.f;
            // Four stable strata on the solar disk. The hero mask is excluded
            // here because self-shadowing was integrated in illuminate().
            for(int i=0;i<4;i++){
                float2 lens=float2((float(i)+.5f)*.25f,fract(.08f+.618034f*float(i)));
                if(occludedScene(p.pos,sunAt(lens),.0005f,700.f,
                                 flightScene,sceneTable,visibility&3u))occlusion+=.25f;
            }
        }
        key+=engineLight(p,m,-ray,disc.yx,c,SCENE_INPUTS);
        float3 directSky=diffuseSky(probe,m.n);
        float nearAO=1.f;
        if(p.kind!=4 && p.kind!=5 && dot(m.diffuse,m.diffuse)>.00012f){
            float2 hemi=disk(fract(r+float2(.762f,.655f)));
            float3 d=layerToWorld(float3(hemi,sqrt(max(0.f,1.f-dot(hemi,hemi)))),m);
            Hit occ;
            if(intersectScene(originAt(p,m),d,.0006f,5.f,SCENE_INPUTS,occ))
                nearAO=.22f+.78f*sm(.02f,5.f,occ.distance);
        }
        float3 ibl=m.diffuse*(1.f-m.f0)*directSky*nearAO;
        ibl+=reflectedLight(p,m,-ray,r,disc,c,land,probe,SCENE_INPUTS,dist);
        float conductor=sm(.09f,.40f,max(m.f0.r,max(m.f0.g,m.f0.b)));
        bool tile=p.family==4 || p.family==5 || p.family==202;
        // Approximate the energy of the untraced interreflections on steel.
        // Ceramic seams and the lattice underneath the catwalks are recessed.
        float ambient=p.kind>=6 ? mix(tile?.861f:.94f,1.089f,conductor) :
                        (p.kind==4 || p.kind==5 ? .976f:.83f);
        surface=haze.xyz+haze.w*(key+ibl*ambient);
        diffuseColor=m.diffuse;
        specularColor=m.f0;
        normal=m.n;
        gloss=sqrt(sqrt(m.ax*m.ay));
        skip=(p.kind==4 || p.kind==5 || (p.kind>=6 && conductor>.65f && dist>50.f))?1.f:0.f;
        if(p.kind>=6)mask=max(mask,mix(.47f,.70f,conductor));
        else if(p.kind!=4 && p.kind!=5)mask=max(mask,.38f);
        if(p.kind<4)skip=1.f;
        // Reapply the old rigid transform to the exact same material point.
        int kind=(first.instance==5u || first.instance==6u) ? -p.kind:p.kind;
        if(kind>=6 && (kind-6>=int(prev.focus.w) ||
             c.ships[kind-6].axis.w!=prev.ships[kind-6].axis.w)){
            mask=1.f;
        }else previous=world(p.local,kind,prev,true)-prev.eye.xyz;
    }else surface=environmentAlong(eye,ray,true);
    float4 fog=segment(eye,ray,stop,c,.27f+.46f*r.x,visibility,AIR_INPUTS);
    if(dot(ray,keyDir)>.87f && c.right.w>146.f)
        surface+=sunShaft(eye,ray,stop,r.x,disc,cells,SCENE_INPUTS);
    float3 hdr=fog.rgb+fog.w*surface;
    float mist=1.f-fog.w;
    float fire=sm(.97f,2.6f,max(fog.r,max(fog.g,fog.b)));
    mask=max(mask,max(fire,.26f*mist));
    if(bend.w>nearPlane)mask=max(mask,.50f);
    if(c.focus.x>0.f && c.focus.x<1.f)mask=max(mask,.02f);
    float2 motion=(projectUV(previous,prev)-uv)*s.size;
    if(s.reset)motion=0;
    color.write(half4(half3(clamp(hdr,0.f,255.f)),1.h),px);
    depth.write(float4(nearPlane/max(nearPlane,depthZ)),px);
    velocity.write(half4(half2(clamp(motion,-s.size,s.size)),0.h,0.h),px);
    normals.write(half4(half3(normal),1.h),px);
    diffuse.write(half4(half3(mix(diffuseColor,float3(1),mist)),1.h),px);
    specular.write(half4(half3(specularColor*fog.w),1.h),px);
    rough.write(half4(gloss),px);
    hitLength.write(half4(dist),px);
    reactive.write(half4(mask),px);
    clean.write(half4(skip),px);
    directInfo.write(half4(half3(unblockedSun*fog.w),half(occlusion)),px);
}

// Approximate the film's 180-degree shutter AFTER temporal reconstruction.
// Reject a sample from the wrong side of a depth or motion discontinuity.
kernel void shutter(constant SampleFrame &s [[buffer(0)]],
        texture2d<half,access::sample> hdr [[texture(0)]],
        texture2d<half,access::sample> motion [[texture(1)]],
        texture2d<float,access::sample> depth [[texture(2)]],
        texture2d<half,access::write> dst [[texture(3)]],
        texture2d<half,access::sample> directInfo [[texture(4)]],
        texture2d<half,access::sample> incident [[texture(5)]],uint2 p [[thread_position_in_grid]]){
    constexpr sampler point(coord::normalized,address::clamp_to_edge,filter::nearest);
    float2 size=float2(dst.get_width(),dst.get_height());
    float2 uv=(float2(p)+.5f)/size;
    float2 q=uv-s.jitter/s.size;
    float z=depth.sample(point,q).r;
    float2 m=float2(motion.sample(point,q).xy);
    // Dilation by the nearest foreground *velocity*, never by its colour.
    // This lets a thin arm sweep across the sky over the half-frame shutter.
    float front=z;
    float2 lead=m;
    if(z<.009f && (z<.001f || length(m)>1.55f)){
        for(int i=0;i<4;i++){
            float2 offset=i<2 ? float2(i?1.55f:-1.55f,0) : float2(0,i==2?1.55f:-1.55f);
            float2 tap=q+offset/s.size;
            float zd=depth.sample(point,tap).r;
            if(zd>front*1.26f && zd>.00060f){
                front=zd;
                lead=float2(motion.sample(point,tap).xy);
            }
        }
    }
    bool edge=front>z;
    float2 vel=lead*s.rate/s.size;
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
        detail=clamp(base-band,-cap,cap)*mix(.16f,.68f,dark)*reach;
    }
    float weight=1;
    if(len>1.2f){
        int n=min(6,int(ceil(len*.21f)));
        float2 delta=vel*(.5f/float(2*n+1))*min(1.f,48.f/len);
        for(int i=-n;i<=n;i++){
            if(i==0)continue;
            float2 dt=float(i)*delta;
            float other=depth.sample(point,q+dt).r;
            float2 dm=float2(motion.sample(point,q+dt).xy)-lead;
            float agreement=1.f-sm(1.f+.12f*len,3.f+.22f*len,length(dm));
            float swept=sm(.54f,.85f,other/front);
            float3 tap=float3(hdr.sample(volumeClamp,uv+dt).rgb);
            if(edge){
                rgb+=mix(base,tap,swept*agreement);
                weight+=1.f;
            }else{
                float w=(1.f-sm(1.13f,1.44f,other/z))*mix(.85f,agreement,swept);
                rgb+=tap*w;
                weight+=w;
            }
        }
    }
    float3 resolved=max(rgb/weight+detail/(1.f+.048f*len),0.f);
    float shadow=saturate(float(directInfo.sample(volumeClamp,q).a)-1.f);
    if(shadow>0.f) {
        // Estimate only the direct fraction on this receiver. Preserve
        // ambient sky, aerosol and exhaust illumination inside the shadow.
        float3 solar=0,allLight=0;
        for(int j=-2;j<=2;j++)for(int i=-2;i<=2;i++){
            float2 tap=q+float2(i,j)/s.size;
            float4 a=float4(directInfo.sample(point,tap));
            float f=(a.a>.5f ? 1.f:0.f)/(1.f+float(i*i+j*j)*.24f);
            solar+=a.rgb*f;
            allLight+=float3(incident.sample(point,tap).rgb)*f;
        }
        resolved*=1.f-shadow*saturate(solar/max(allLight,.002f));
    }
    dst.write(half4(half3(resolved),1.h),p);
}
vertex float4 screenVertex(uint id [[vertex_id]]){
    return float4(id==2?3.f:-1.f,id==1?3.f:-1.f,0.f,1.f);
}
// Only the presentation pass can read the old movie, never the renderer.
fragment half4 presentFrame(float4 p [[position]],texture2d<half,access::read> rgba [[texture(0)]],
                           texture2d<half,access::read> old [[texture(1)]],
                           constant float &split [[buffer(0)]]){
    float x=split*float(rgba.get_width());
    if(split>0.f && split<1.f && abs(p.x-x)<1.5f)return half4(.86h,.99h,.93h,1.h);
    return p.x<x?old.read(uint2(p.xy)):rgba.read(uint2(p.xy));
}

// Diagnostics only. Compare the rasterized target against independently
// traced primary visibility and verify the actual MetalFX HDR output.
kernel void checkVisibility(constant Cue &c [[buffer(0)]],constant SampleFrame &s [[buffer(1)]],
    SCENE_ARGS,device atomic_uint *counts [[buffer(4)]],
    texture2d<uint,access::read> raster [[texture(0)]],depth2d<float,access::read> z [[texture(1)]],
    texture2d<half,access::read> resolved [[texture(2)]],uint2 px [[thread_position_in_grid]]) {
    float4 col=float4(resolved.read(px));
    if(!all(isfinite(col)))atomic_fetch_add_explicit(counts+6,1u,memory_order_relaxed);
    if(any(px>=uint2(s.size)))return;
    float2 uv=(float2(px)+.5f+s.jitter)/s.size;
    float3 d=pixelRay(uv,c);
    uint2 id=raster.read(px).xy;
    bool covered=id.x>0;
    Hit h;
    uint visibility=4u;
    bool traced=intersectScene(c.eye.xyz,d,nearPlane,farDistance,SCENE_INPUTS,h);
    if(!traced && !covered)return;
    atomic_fetch_add_explicit(counts,1u,memory_order_relaxed);
    if(covered!=traced){
        atomic_fetch_add_explicit(counts+1,1u,memory_order_relaxed);
        return;
    }
    float dist=nearPlane/max(1.e-8f,z.read(px)*dot(c.dir.xyz,d));
    if(abs(h.distance-dist)>.02f)atomic_fetch_add_explicit(counts+2,1u,memory_order_relaxed);
    if(h.primitive!=id.x-1)atomic_fetch_add_explicit(counts+3,1u,memory_order_relaxed);
    if(h.instance!=uint(c.focus.z)+7)atomic_fetch_add_explicit(counts+4,1u,memory_order_relaxed);
    Hit r={dist,7u+uint(c.focus.z),id.x-1,
           float2(id.y&65535u,id.y>>16)/65535.f};
    SurfacePoint p;
    decodeHit(r,c,SCENE_INPUTS,p);
    if(distance(p.pos,c.eye.xyz+d*dist)>.02f)atomic_fetch_add_explicit(counts+5,1u,memory_order_relaxed);
}
