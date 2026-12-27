#include <metal_stdlib>
using namespace metal;
using vec2 = float2;
using vec3 = float3;
using vec4 = float4;
// The build script inserts common, material, exhaust and air from the browser renderer.
// __SHARED__

// __FPV__
// __TOWER__
// Metric of the two uniform 3-D lattices. One cell spans two reference pixels.
constexpr sampler trilinear(coord::normalized, address::repeat, filter::linear);
constexpr sampler volumeClamp(coord::normalized, address::clamp_to_edge, filter::linear);
constant float3 lattice = float3(320, 384, 152);
constant float3 inverseField = .5f / lattice;
float3 originFor(int frame) { return float3(-50, frame < 0 ? -105.f : 260.f, -152); }
struct Billow {
    float4 sphere;
    float4 change;
};
typedef texture3d<half, access::sample> Grid;
// Three-dimensional cellular distance. The volume is periodic, rotated at
// each octave and transported with the plume so individual curls stay coherent.
kernel void worley(uint3 cell [[thread_position_in_grid]], Grid rng [[texture(0)]],
                   texture3d<half, access::write> dst [[texture(1)]]) {
    float3 p = (float3(cell) + .5f) * (.0625f);
    int3 k = int3(floor(p));
    float closest = 4;
    for (int z = -1; z <= 1; z++)
        for (int y = -1; y <= 1; y++)
            for (int x = -1; x <= 1; x++) {
                int3 b = k + int3(x, y, z);
                uint3 index = uint3((b + 12) % 12);
                float3 center = float3(b) + .056f + .888f * float3(rng.read(index).xyz);
                closest = min(closest, dot(center - p, center - p));
            }
    dst.write(half4(sqrt(closest)), cell);
}
float3 turn(float3 p) {
    return float3(dot(p, float3(0, .8, .6)), dot(p, float3(-.8, .36, -.48)), dot(p, float3(-.6, -.48, .64)));
}
float curl(Grid cells, float3 p) { return .538f - float(cells.sample(trilinear, p / 12.f, level(0)).x); }
float4 randomCell(Grid tex, float3 p) {
    float3 f = fract(p);
    float3 s = f * f * (3.f - 2.f * f);
    float3 a = s * s + (1.f - s) * (1.f - s);
    float noiseScale = rsqrt(a.x * a.y * a.z);
    return (float4(tex.sample(trilinear, (p + s - f + .5f) / 128.f, level(0))) - .5f) * .599f * noiseScale +
           .5f;
}
float2 readField(Grid field, float3 uv) { return float2(field.sample(volumeClamp, uv, level(0)).xy); }
float3 sunDir(bool high) {
    return high ? normalize(float3(-.72, -.68, -.197)) : normalize(float3(.59, -.84, -.14));
}
kernel void densityMap(uint3 cell [[thread_position_in_grid]], constant int &frame [[buffer(0)]],
                       constant Billow *centers [[buffer(1)]], Grid rng [[texture(0)]],
                       texture3d<half, access::write> field [[texture(1)]], Grid cells [[texture(4)]]) {
    bool high = frame < 0;
    float time = high ? 0.f : float(frame) / 2900.f;
    float3 p = originFor(frame) + (float3(cell) + .5f) * 2.f;
    if (!high && p.y < 474 - time * 230 && p.x > 203) {
        field.write(half4(-44, 0, 0, 0), cell);
        return;
    }
    float3 samplePoint = p;
    float3 flow = float3(mix(-38.f, 13.f, sm(140, 441, p.x)), mix(-167.f, -80.f, sm(430, 865, p.y)), -14);
    float3 wind = turn(p - flow * time);
    float3 warp = randomCell(rng, wind * .011f + time * .42f).xyz - .5f;
    float3 middle = randomCell(rng, turn(wind.zxy * .024f + warp * .67f) - time * .53f).yzx - .5f;
    float3 fine = randomCell(rng, turn(wind.yzx * .058f + middle * .63f) + time * .79f).xyz - .5f;
    float3 offsets = high ? float3(17, 8, 3) : float3(28, 13, 5);
    samplePoint += warp * offsets.x + middle * offsets.y + fine * offsets.z;
    float dist = -110, dust = 0;
    for (int j = 0; j < 64; j++) {
        Billow b = centers[j];
        if (b.sphere.w == 0)
            break;
        float4 ball = b.sphere + float4(b.change.xy, -15.f, b.change.z) * time;
        float3 delta = samplePoint - ball.xyz;
        float d = ball.w - length(delta);
        float k = high ? 8 : 12;
        float weight = sm(-k, k, d - dist);
        float h = max(0.f, k - abs(d - dist)) / k;
        dust = mix(dust, b.change.w, weight);
        dist = max(d, dist) + .25f * k * h * h;
    }
    if (dist > -34.f) {
        float3 q = turn(wind.zxy + warp * 17.f + middle * 8.5f + fine * 3.9f);
        float scale = high ? .64f : 1.01f;
        float3 w1 = q / (46.f * scale) + time * float3(-.14, .5, -.4);
        float3 w2 = turn(w1.yxz * 2.13f) + time * float3(.23, .42, .28);
        float3 w3 = turn(w2.xzy * 2.04f) - time * .45f;
        float3 w4 = turn(w3.zyx * 2.17f) + time * .23f;
        dist += scale * (41.f * curl(cells, w1) + 19.f * curl(cells, w2) + 8.5f * curl(cells, w3) +
                         4.f * curl(cells, w4));
        dist -= high ? 8.f : 10.43f;
        dist -= 6.2f * dust;
        if (!high) {
            float g = sm(4, 145, p.x) * sm(279, 163, p.x);
            dist -= g * 7.f * sm(899, 760, p.y);
        }
        dust = saturate(dust + .22f * warp.y + .10f * middle.x);
    }
    field.write(half4(dist, dust, 0, 0), cell);
}
kernel void lightMap(uint3 cell [[thread_position_in_grid]], constant int &frame [[buffer(0)]],
                     Grid field [[texture(1)]], texture3d<half, access::write> light [[texture(2)]]) {
    float3 uv = (float3(cell) + .5f) / lattice;
    float2 q = readField(field, uv);
    bool high = frame < 0;
    if (q.x < -16 || q.x > 53) {
        light.write(half4(q.x < 0 ? 1.h : 0.h), cell);
        return;
    }
    float3 ds = inverseField * sunDir(high);
    float total = 0, dist = 1, step = 1.95;
    for (int i = 0; i < 10; i++) {
        float3 s = uv + ds * (dist + step * .5f);
        if (s.y < 0 || s.z < 0 || s.x > 1)
            break;
        float2 a = readField(field, s);
        total += step * sm(-6, 12, a.x) * mix(.103f, .062f, a.y);
        dist += step;
        step *= 1.43f;
        if (total > 5.f)
            break;
    }
    light.write(half4(exp(-total)), cell);
}
// Intersect the view ray with the moving Flight 16 condensation field. The long
// lens originally accumulated down Z. The same lobes now wrap the launch site.
float4 steam(float3 eye,float3 ray,float farZ,Grid field,Grid light,Grid cells,constant Cue &c,float j,bool high){
    float m=high?.55f:.798f;
    float vertical=high?.755f:m+.42f*sm(55,910,c.right.w);
    float depthScale=high?.266f:.94f;
    float3 start=float3(265,924,0)+float3(dot(eye,across),-eye.z,dot(eye,forward))*float3(m,vertical,depthScale);
    float3 d=float3(dot(ray,across),-ray.z,dot(ray,forward))*float3(m,vertical,depthScale);
    float3 o=originFor(high?-1:0);
    float3 t0=(o-start)/(d+float3(1e-7)),t1=(o+2.f*lattice-start)/(d+float3(1e-7));
    float3 low=min(t0,t1), hi=max(t0,t1);
    float step=max(0.f,max(low.x,max(low.y,low.z)));
    float stop=min(farZ,min(hi.x,min(hi.y,hi.z)));
    if(step>=stop)return float4(0);
    float rate=length(d);
    step+=j*1.65f/rate;
    float3 col=0;
    float T=1;
    float time=c.right.w/1450.f;
    for(int i=0;i<178 && step<stop && T>.006f;i++){
        float3 p=start+d*step, uv=(p-o)*inverseField;
        float2 s=readField(field,uv);
        if(s.x< -8){step+=clamp(-.58f*s.x,2.f,23.f)/rate;continue;}
        float dust=saturate(s.y);
        float3 pos=eye+ray*step;
        float3 q=turn(p.zxy*.071f+time*float3(1,1,4));
        float rip=5.6f*curl(cells,q)+2.8f*curl(cells,turn(q*2.1f));
        float dens=sm(-6.-dust*4.,7.,s.x+rip)*mix(.144f,.055f,dust);
        dens*=sm(2,28,abs(p.z-152))*sm(2,28,abs(p.z+152))*sm(-49,0,p.x)*sm(588,540,p.x);
        float radius=length(pos.xy);
        // Let the wash spread along the pad once the first stack clears.
        // The upper gap leaves both flights visible at the low crossover.
        float wake=sm(290,570,c.right.w)*sm(64,134,pos.z)*sm(276,134,radius);
        float settling=sm(395,592,c.right.w);
        float hollow=max(sm(105,18,radius),wake);
        if(!high){
            // Ground fog is below the catch rail. Exhaust can still light
            // it from above while the silhouette of the tower stays clear.
            float cleared=sm(10,49,pos.z)*sm(335,142,radius)*settling;
            dens*=1.f-.999f*cleared;
            dens*=1.f-.92f*sm(40,196,pos.z)*settling;
            dens*=1.f-.93f*sm(700,1210,c.right.w);
        }
        dens*=1-hollow*sm(1,40,pos.z)*.997f;
        dens*=sm(-148,-110,p.z)*sm(150,103,p.z);
        if(high) {
            // Keep the shaft of air above the tower open, with sunlit
            // banks in the middle distance that pass above and below us.
            dens*=sm(205,288,radius)*sm(635,950,pos.z+300.f)*sm(1280,930,step);
            dens*=mix(.052f,.83f,sm(78,185,c.right.w))*(1.f-.84f*sm(1220,1395,c.right.w));
        }
        float dz=1.55f+sm(4,21,s.x)*1.42f;
        if(dens>1.e-5){
            float bounce=powr(float(light.sample(volumeClamp,uv,level(0)).x),.74f);
            float3 vapor=mix(float3(.206,.169,.135),float3(.973,.782,.519),bounce);
            float3 sand=mix(float3(.152,.086,.047),float3(.595,.309,.124),bounce);
            float3 radiance=mix(vapor,sand,dust)*(.944f+.051f*rip);
            float hot=bell(length(pos.xy)/81.f)*sm(410,310,pos.z);
            radiance+=float3(.45,.185,.122)*hot;
            if(high){
                float3 frost=mix(float3(.136,.194,.325),float3(.924,.856,.755),bounce);
                radiance=mix(frost*(.94f+.045f*rip),horizon(ray),.12f+.49f*sm(250,965,step));
            }
            float opacity=1-exp(-dens*dz);
            col+=radiance*T*opacity;
            T*=1-opacity;
        }
        step+=dz/rate;
    }
    return float4(col,1-T);
}

// Intersect every local exhaust axis in world metres. Evaluate the original
// burn profile at the source gate scale, with details resolved at close range.
float3 jets(float3 eye,float3 ray,float farZ,constant Exposure &e,Grid cells,float frame) {
    float lengthM=e.fx.y;
    if(lengthM<.18f)return 0;
    float3 a=-e.axis.xyz, origin=eye-e.base.xyz;
    float proj=dot(ray,a), denom=max(.00001f,1-proj*proj);
    float s=(dot(origin,a)-dot(origin,ray)*proj)/denom;
    if(s< -24 || s>lengthM*1.59f+24)return 0;
    float t=clamp(s,0.f,lengthM*1.39f);
    float depth=dot(t*a-origin,ray);
    float3 delta=origin+ray*depth-t*a;
    float width=e.fx.z;
    if(depth<0 || depth>farZ+1 || dot(delta,delta)>sq(2.85f*width+2))return 0;
    float r=length(delta);
    float x=dot(delta,cross(a,ray))*rsqrt(denom);
    int type=int(e.axis.w);
    float u=e.fx.x;
    float rise=sm(-.12,.41,s);
    float distortion=curl(cells,delta*.37f+float3(0,frame*.06f,t*.39f-frame*.14f));
    float turbulenceFine=curl(cells,delta*1.13f+float3(0,-frame*.03f,t*1.32f-frame*.45f));
    float f=t/max(.01f,lengthM);
    float q=x+(distortion+.58f*turbulenceFine)*min(width,4.f)*sm(0,.82,f)*.42f;
    float opacity=e.fx.w*sm(-7.,0.,s)*sm(1.45,1.19,f);
    Exhaust base=burn(float2(q,t)*.8f,opacity,type,u,.8f*lengthM,width*.8f);
    // Limit the bright core to the nozzle ring before it expands into
    // the broader, turbulent reference plume. Fade near end-on views.
    float throat=min(width,4.04f*e.base.w);
    float diffuser=throat+(width*1.72f-throat)*sm(.0,.51,f);
    float envelope=sm(diffuser*1.36f+.3f,diffuser*.67f,abs(q));
    float3 color=(base.flame*rise+base.aura)*envelope;
    float w=max(.24f,width);
    float cone=bell(q/(max(.18f,mix(throat,w,sm(0,.25,f)))*(.296f+.078f*f)))*sm(1.2,.08,f)*rise;
    float waves=.78f+.26f*cos(t*3.f+distortion*3.f);
    float3 hot=type==1?float3(1.85,.893,.55):float3(.85,.97,1.67);
    float3 cold=type==1?float3(.886,.183,.075):float3(1.26,.481,.185);
    float3 core=mix(hot,cold,sm(.023,.58,f));
    float fine=clamp(.92f+distortion*.89f+turbulenceFine*.47f,.2f,1.6f);
    color+=opacity*cone*core*waves*(type==1?1.21f:1.43f);
    color+=opacity*bell(r/(w*1.03f))*sm(1.,.31,f)*sm(-2,1,s)*cold*.108f*envelope;
    float shock=sm(.21,.015,f)*bell(q/max(.14f,.63f*throat))*
                (.71f+.29f*cos(4.63f*t+distortion))*rise;
    color+=float3(.76,.93,1.72)*shock*opacity;
    // Separate the round nozzle glare from the axial exhaust response.
    float nozzleDepth=-dot(origin,ray);
    float halo=bell(length(origin+ray*nozzleDepth)/max(.48f,min(w,6.7f*e.base.w)));
    float3 glare=hot*halo*.39f*e.fx.w*sm(1.f,-.8f,nozzleDepth-farZ);
    color*=sm(2.85f*width+2,1.87f*width+.8f,r)*sm(-min(7.f,w),.01f,s);
    color*=sm(1.f,-.1f,depth-farZ)*.82f+.18f;
    if(depth>farZ)color*=sm(1.f,0.f,depth-farZ);
    return (color*mix(1.f,fine,sm(.03,.33,f))+glare)*sm(0,.5,lengthM)*sm(1.39,1.23,f);
}
float3 background(float3 eye,float3 dir) {
    float3 base=horizon(dir);
    if(dir.z<0)return seaHaze(eye,dir);
    float2 q=dir.xy/max(.09f,dir.z)*.87f+eye.xy*.00057f;
    q=spin(q,.76f);
    float cloud=turbulence(q*float2(1,1.51)+.62f*turbulence(q*3.9f));
    float detail=turbulence(q*float2(5.2,8.6)+1.47f*cloud);
    float rim=sm(.52,.84,cloud*.7f+detail*.3f);
    float cirrus=sm(.39,.89,.63f*cloud+.37f*detail)*sm(.07,.29,dir.z)*.30f;
    base=mix(base,float3(.81,.75,.68),cirrus*(.165f+.19f*rim));
    return base;
}
// One local, scene-linear panorama for the exposure. Weight towards the nearby
// tracked axis and stay at that axis near the catch so the reflected arms
// rotate around the tank at the correct point in the take.
kernel void reflectScene(constant Cue &c [[buffer(0)]], TOWER_ARGS,
    texture2d<float> land [[texture(0)]],texture2d<half,access::write> dst [[texture(1)]],
    Grid field [[texture(2)]],Grid shadow [[texture(3)]],Grid cells [[texture(4)]],
    Grid cirrus [[texture(5)]],Grid cirrusLight [[texture(6)]],uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f)/float2(dst.get_width(),dst.get_height());
    float2 a=(uv-.5f)*float2(2*M_PI_F,M_PI_F);
    float3 ray=float3(cos(a.x)*cos(a.y),sin(a.x)*cos(a.y),sin(a.y));
    float3 eye=c.focus.xyz;
    float weights=1.f;
    for(int i=0;i<int(c.focus.w);i++){
        constant Exposure &e=c.ships[i];
        float3 q=e.center.xyz-c.focus.xyz;
        float w=90.f*sm(380,105,length(q))*exp(-dot(q,q)/15300.f);
        eye+=e.center.xyz*w;
        weights+=w;
    }
    eye/=weights;
    eye.z=max(eye.z,6.f);
    float farZ=ray.z<-.0001f ? eye.z/-ray.z : 50000.f;
    float4 hit=traceTower(eye,ray,c,TOWER_INPUTS);
    float3 col=background(eye,ray);
    if(hit.w>0 && hit.w<farZ){
        farZ=hit.w;
        col=hit.xyz;
    } else if(ray.z<0){
        float2 p=eye.xy+ray.xy*farZ-float2(-3846.847,-1263.34);
        float2 edge=float2(dot(p,float2(.8021,.5972)),dot(p,float2(.5972,-.8021)));
        float2 size=float2(5440,2688), dist=min(edge,size-edge);
        float weight=sm(15,405,min(dist.x,dist.y));
        constexpr sampler coast(coord::normalized,address::clamp_to_edge,filter::linear,mip_filter::linear);
        float lod=clamp(log2(max(1.f,farZ*.009f)),0.f,10.f);
        float3 sand=toLinear(land.sample(coast,edge/size,level(lod)).rgb);
        float3 ground=mix(sand*float3(.91,.82,.73),horizon(ray),1.f-exp(-.00063f*farZ));
        col=mix(col,ground,weight);
    }
    float4 air=steam(eye,ray,farZ,field,shadow,cells,c,.5f,false);
    float4 vapor=steam(eye,ray,farZ,cirrus,cirrusLight,cells,c,.5f,true);
    // The solar disc is evaluated analytically in the material BRDF.
    col=over(air,over(vapor,min(col,float3(1.55f))));
    dst.write(half4(half3(col),1.h),px);
}

kernel void compose(constant Cue &c [[buffer(0)]],constant int &sampleID [[buffer(1)]],
    texture2d<half,access::read> surface [[texture(0)]],depth2d<float,access::read> depth [[texture(1)]],
    Grid field [[texture(2)]],Grid shadow [[texture(3)]],
    texture2d<half,access::read_write> dst [[texture(4)]],Grid cells [[texture(5)]],
    Grid cirrus [[texture(6)]],Grid cirrusLight [[texture(7)]],uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f)/float2(dst.get_width(),dst.get_height());
    float2 q=(uv-.5f)*float2(2*aspect,-2)*c.eye.w;
    float3 d=c.dir.xyz+c.right.xyz*(q.x+c.dir.w)+c.up.xyz*(q.y+c.up.w);
    float3 ray=normalize(d), eye=c.eye.xyz;
    float farZ=nearPlane*length(d)/max(1.e-6f,1.f-depth.read(px));
    float4 geometry=float4(surface.read(px));
    float3 col=over(geometry,background(eye,ray));
    float offset=hash12(float2(px)+float(sampleID)*.24f);
    float4 air=steam(eye,ray,farZ,field,shadow,cells,c,offset,false);
    float4 cloud=steam(eye,ray,farZ,cirrus,cirrusLight,cells,c,offset,true);
    float3 fire=0;
    for(int i=0;i<int(c.focus.w);i++){
        constant Exposure &e=c.ships[i];
        float3 v=e.base.xyz-eye;
        float z=dot(v,ray);
        if(z< -e.fx.y*1.48f-10 || dot(v,v)-z*z>sq(e.fx.y*1.48f+e.fx.z*3+4))continue;
        float coverage=sm(86,345,e.base.z);
        float light=1-air.w*mix(.97f,.29f,coverage);
        fire+=jets(eye,ray,farZ,e,cells,c.right.w)*light;
    }
    col=over(air,over(cloud,col))+fire;
    if(sampleID) col=mix(float3(dst.read(px).xyz),col,1.f/(1+sampleID));
    dst.write(half4(half3(col),1.h),px);
}

// Integrate highlight spill in linear light, then apply a soft shoulder and slight barrel distortion.
kernel void lens(texture2d<half, access::sample> source [[texture(0)]],
                 texture2d<float, access::write> output [[texture(1)]],
                 constant Cue &c [[buffer(0)]],constant int &index [[buffer(1)]],
                 uint2 pixel [[thread_position_in_grid]]) {
    float2 uv=(float2(pixel)+.5f)/float2(output.get_width(), output.get_height());
    float2 step=1.f/float2(output.get_width(),output.get_height());
    float2 axis=uv-.5f;
    float radius=dot(axis*float2(aspect,1),axis*float2(aspect,1));
    float2 p=uv-axis*sm(180,330,index)*(.063f-.21f*radius);
    float3 base=float3(source.sample(volumeClamp,p,level(0)).rgb);
    float3 scatter=0,glow=0;
    for (int j=0;j<10;j++) {
        float angle=float(j)*M_PI_F*.2f;
        float2 offset=step*float2(cos(angle),sin(angle));
        float3 near=float3(source.sample(volumeClamp,p+offset*.95f,level(0)).rgb);
        float3 mid=float3(source.sample(volumeClamp,p+offset*4.2f,level(0)).rgb);
        float3 far=float3(source.sample(volumeClamp,p+offset*13.f,level(0)).rgb);
        scatter+=near;
        glow+=max(mid-.79f,0.f)+max(far-.91f,0.f)*.51f;
    }
    float3 filtered=base*.69f+scatter*.031f+glow*.0083f;
    filtered.b+=.16f*(float(source.sample(volumeClamp,p+axis*step*2,level(0)).b)-base.b);
    filtered.r+=.14f*(float(source.sample(volumeClamp,p-axis*step*2,level(0)).r)-base.r);
    filtered*=1.f-.78f*radius;
    filtered*=float3(1.018,1.032,1.067);
    filtered=filtered*(1.07f+.041f*sm(.09,.45,filtered.g))-.008f;
    float3 high=max(filtered-.505f,0.f);
    float3 display=min(max(filtered,0.f),.505f)+high/(1.f+high/.495f);
    display=powr(saturate(display),float3(1.f/2.2f))*1.03f-.016f;
    float grain=hash12(float2(pixel)+float2(index*13.764f,index*7.4f))-.5f;
    display+=grain*.014f;

    output.write(float4(display,1),pixel);
}
