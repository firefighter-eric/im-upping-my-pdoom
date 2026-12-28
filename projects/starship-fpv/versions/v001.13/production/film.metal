#include <metal_stdlib>
using namespace metal;
using vec2 = float2;
using vec3 = float3;
using vec4 = float4;
// The build script inserts common, material, exhaust and air from the browser renderer.
// __SHARED__

// __FPV__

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
// __NOZZLES__
// __FLOW__
// __COASTAL__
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
// Transform a voxel back into the same world coordinates used by steam().
// Thin the two banks around the climb and the S43 descent in the density
// lattice itself. The illumination field, reflected paths and eye rays then
// all see the same cloud edge. No screen mask or camera-relative clipping.
float shapeCoastalBank(float3 voxel,float dist,float perturb) {
    float3 p=across*((voxel.x-265.f)/.55f)+forward*(voxel.z/.266f);
    p.z=(924.f-voxel.y)/.755f;
    float2 corridor=float2(374.51f,-12.674f)+float2(0,14)
        +float2(-99.f,107.f)*sm(454.f,1120.f,p.z);
    float r=length(p.xy-corridor);
    // The returning stage moves about 3 m per frame through the bank.
    // Spread the dense core well behind it. Keep distant cloud detail.
    float ship=(r-111.f)*.34f;
    float2 crossRange=float2(146.f,331.f)+float2(-.026f,.378f)*(p.z-630.f);
    float climb=(length(p.xy-crossRange)-78.f)*.37f;
    float d=min(ship,climb)+perturb*6.2f;
    float k=10.f;
    float h=max(k-abs(dist-d),0.f);
    return min(dist,d)-.25f*h*h/k;
}
kernel void densityMap(uint3 cell [[thread_position_in_grid]], constant int &frame [[buffer(0)]],
                       constant Billow *centers [[buffer(1)]], Grid rng [[texture(0)]],
                       texture3d<half, access::write> field [[texture(1)]], Grid cells [[texture(4)]]) {
    bool high = frame < 0;
    float time = high ? 0.f : float(frame) / 3380.f;
    // Keep world-space bounds fixed at either grid resolution.
    float3 dim=float3(field.get_width(),field.get_height(),field.get_depth());
    float3 p = originFor(frame) + (float3(cell)+.5f) * (2.f*lattice/dim);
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
    if(high)dist=shapeCoastalBank(p,dist,warp.x+.39f*middle.z);
    field.write(half4(dist, dust, 0, 0), cell);
}
kernel void lightMap(uint3 cell [[thread_position_in_grid]], constant int &frame [[buffer(0)]],
                     Grid field [[texture(1)]], texture3d<half, access::write> light [[texture(2)]]) {
    float3 uv = (float3(cell)+.5f)/float3(field.get_width(),field.get_height(),field.get_depth());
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
float4 steam(float3 eye,float3 ray,float farZ,Grid field,Grid light,Grid cells,constant Cue &c,float j,bool high,float stepScale=1.f){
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
    step+=j*2.35f*stepScale/rate;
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
        // Keep some sunlit edge structure as the camera clears the wash.
        float shear=sm(90,152,c.right.w)*(1.f-settling)*sm(6.f,27.f,radius)*sm(102.f,47.f,radius);
        dens*=1-hollow*sm(1,40,pos.z)*(.997f-.057f*shear*sm(-2.f,3.f,rip));
        dens*=sm(-148,-110,p.z)*sm(150,103,p.z);
        if(high) {
            // Keep the shaft of air above the tower open, with sunlit
            // banks in the middle distance that pass above and below us.
            dens*=sm(205,288,radius)*sm(635,950,pos.z+300.f)*sm(1280,930,step);
            dens*=mix(.052f,.83f,sm(78,185,c.right.w))*(1.f-.84f*sm(1220,1395,c.right.w));
        }
        // Empty regions already advance by their signed distance.
        float dz=(1.55f+sm(4,21,s.x)*1.42f)*(high?1.54f:1.78f)*stepScale;
        if(dens>1.e-5){
            float bounce=powr(float(light.sample(volumeClamp,uv,level(0)).x),.74f);
            float3 vapor=mix(float3(.206,.169,.135),float3(.973,.782,.519),bounce);
            float3 sand=mix(float3(.152,.086,.047),float3(.595,.309,.124),bounce);
            float3 radiance=mix(vapor,sand,dust)*(.944f+.051f*rip);
            if(!high){
                // Sun-facing curls catch more light before the dark centre
                // of each roll. Use the density gradient of the source grid.
                float3 dsun=float3(dot(keyDir,across)*m,-keyDir.z*vertical,dot(keyDir,forward)*depthScale);
                float s2=readField(field,uv+dsun*(7.3f*inverseField)).x;
                float silver=sm(-2.f,8.3f,s.x-s2+.36f*rip);
                float forwardLight=powr(saturate(dot(ray,keyDir)),9.f);
                radiance*=.86f+.28f*silver;
                radiance+=float3(1.f,.728f,.459f)*forwardLight*silver*.41f;
            }
            float hot=bell(length(pos.xy)/81.f)*sm(410,310,pos.z);
            float leave=sm(90,145,c.right.w);
            radiance+=float3(.45,.185,.122)*hot*(1.f-leave);
            if(!high && leave>0){
                constant Exposure &emit=c.ships[int(c.focus.z)];
                float3 delta=emit.base.xyz-pos;
                float ahead=dot(emit.axis.xyz,delta);
                float radial2=max(0.f,dot(delta,delta)-ahead*ahead);
                float scale=emit.axis.w==1.f?1.f:.52f;
                float width=12.f+max(0.f,ahead)*.45f;
                float wash=sm(-8,10,ahead)*exp(-1.85f*radial2/sq(width));
                float power=1200.f*scale/(530.f+dot(delta,delta)*.25f);
                radiance+=plumeTemperature(emit)*power*wash*emit.fx.w*leave;
            }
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
    float width=mix(e.fx.z,min(e.fx.z,4.08f),sm(112,182,frame)*float(e.axis.w==3.f));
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
    float flow=sm(90,134,frame);
    float waves=.78f+.26f*cos(t*3.f+distortion*3.f+
                 flow*(1.9f*turbulenceFine+.18f*t*distortion));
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
    float3 body=(color*mix(1.f,fine,sm(.03,.33,f))+glare)*sm(0,.5,lengthM)*sm(1.39,1.23,f);
    // Blend the near field into the broad plume as the jets mix. Suppress
    // the legacy flash at the base while individual emitters are resolved.
    float ignition=sm(2.4f,3.05f,u)*sm(4.36f,3.53f,u);
    float riseMix=sm(90,124,frame);
    float spread=sm(.36f,max(.5f,min(lengthM*.56f,type==1?13.f:8.3f)),t);
    float power=mix(type==1?.048f:.055f,type==1?.90f:.78f,spread);
    if(type==3)power*=1.f-.75f*ignition;
    float flutter=clamp(1.f+.55f*distortion+.46f*turbulenceFine,.36f,1.35f);
    body*=mix(float3(1),mix(float3(.64,.62,1.26),float3(1.13,.84,.72),spread)*flutter,riseMix*.82f);
    return body*mix(1.f,power,riseMix);
}
float3 background(float3 eye,float3 dir) {
    float3 base=horizon(dir);
    if(dir.z<0)return seaHaze(eye,dir);
    // A curved shell keeps cloud parallax continuous at the horizon.
    // Flattening the denominator here would stretch clouds into columns.
    float shell=.5f*(dir.z+sqrt(dir.z*dir.z+.0144f));
    float2 q=dir.xy/shell*.87f+eye.xy*.00057f;
    q=spin(q,.76f);
    float cloud=turbulence(q*float2(1,1.51)+.62f*turbulence(q*3.9f));
    float detail=turbulence(q*float2(5.2,8.6)+1.47f*cloud);
    float rim=sm(.52,.84,cloud*.7f+detail*.3f);
    float cirrus=sm(.39,.89,.63f*cloud+.37f*detail)*sm(.07,.29,dir.z)*.30f;
    base=mix(base,float3(.81,.75,.68),cirrus*(.165f+.19f*rim));
    // A broken high cloud deck. The same hemispherical light is seen
    // directly and via metal, ceramic, wet ground and the tower steel.
    float west=sm(.42,.97,dot(dir.xy,normalize(keyDir.xy)));
    float band=sm(.048,.168,dir.z)*sm(.51,.18,dir.z)*west;
    float streak=sm(.33,.8,.58f*cloud+.42f*detail);
    float3 amber=mix(float3(.207,.221,.304),float3(.984,.641,.337),sm(.29,.69,detail));
    base=mix(base,amber,band*(.064f+.38f*streak));
    float east=max(0.f,dot(dir,normalize(float3(.972,.112,.33))));
    float hill=max(0.f,dot(dir,normalize(float3(.36,-.88,.29))));
    base+=float3(.74,.84,1.f)*(.25f+.95f*cloud+.30f*streak)*sm(.03,.21,dir.z)*
        (powr(east,26.f)*.54f+powr(hill,27.f)*.34f);
    return base;
}
// __TRANSPORT__

// Resolve the lens warp in the native preview grid without blurring away a
// narrow seam twice. Bound the cubic reconstruction by local radiance.
float4 cubicWeights(float t) {
    return float4(-.5f*t+t*t*(1.f-.5f*t),1.f+t*t*(-2.5f+1.5f*t),
        .5f*t+t*t*(2.f-1.5f*t),-.5f*t*t*(1.f-t));
}
float3 resolveLens(texture2d<half,access::sample> source,float2 uv,float2 step) {
    float2 p=uv/step-.5f,origin=floor(p);
    float4 x=cubicWeights(p.x-origin.x),y=cubicWeights(p.y-origin.y);
    float3 rgb=0,lo=1.e5f,hi=0;
    for(int j=0;j<4;j++) for(int i=0;i<4;i++) {
        float3 v=float3(source.sample(volumeClamp,(origin+float2(i,j)-.5f)*step,level(0)).rgb);
        rgb+=x[i]*y[j]*v;
        if(i>0 && i<3 && j>0 && j<3){lo=min(lo,v);hi=max(hi,v);}
    }
    return clamp(rgb,lo,hi);
}
// The wide tail comes from an energy-filtered mip chain, not repeated
// point samples of the disk. A sun glint can't turn into a necklace of dots.
kernel void highlightPass(texture2d<half,access::read> source [[texture(0)]],
                          texture2d<half,access::write> pyramid [[texture(1)]],
                          uint2 pixel [[thread_position_in_grid]]) {
    float3 light=max(0.f,float3(source.read(pixel).rgb));
    float value=dot(light,float3(.26f,.61f,.13f));
    float peak=max(light.r,max(light.g,light.b));
    float knee=sm(.56f,1.20f,.55f*value+.45f*peak);
    float3 bright=light*knee/(1.f+peak*.056f);
    pyramid.write(half4(half3(bright),0.h),pixel);
}
constexpr sampler haloSampler(coord::normalized,address::clamp_to_zero,
    filter::linear,mip_filter::linear);
float3 opticalHalo(texture2d<half,access::sample> highlights,float2 uv,float2 step,float radius){
    float mip=log2(max(1.f,radius*.64f));
    float3 sum=float3(highlights.sample(haloSampler,uv,level(mip)).rgb)*.128f;
    // Two staggered rings keep radiance smooth at the sides of the gate.
    for(int i=0;i<16;i++){
        float angle=float(i)*2.39996323f;
        float2 v=float2(cos(angle),sin(angle))*sqrt((float(i)+1.f)*.0625f);
        float2 p=uv+step*v*radius*1.65f;
        float w=.080f-float(i)*.0034f;
        sum+=float3(highlights.sample(haloSampler,p,level(mip)).rgb)*w;
    }
    return sum;
}
// Integrate highlight spill in linear light, then apply a soft shoulder and slight barrel distortion.
kernel void lens(texture2d<half, access::sample> source [[texture(0)]],
                 texture2d<float, access::write> output [[texture(1)]],
                 texture2d<half,access::sample> highlights [[texture(2)]],
                 constant Cue &c [[buffer(0)]],constant int &index [[buffer(1)]],
                 uint2 pixel [[thread_position_in_grid]]) {
    float2 uv=(float2(pixel)+.5f)/float2(output.get_width(), output.get_height());
    float2 step=1.f/float2(output.get_width(),output.get_height());
    float2 axis=uv-.5f;
    float radius=dot(axis*float2(aspect,1),axis*float2(aspect,1));
    float2 p=uv-axis*sm(90,165,c.right.w)*(.063f-.21f*radius);
    float3 base=resolveLens(source,p,step);
    float3 scatter=0;
    for (int j=0;j<10;j++) {
        float angle=float(j)*M_PI_F*.2f;
        float2 offset=step*float2(cos(angle),sin(angle));
        float3 near=float3(source.sample(volumeClamp,p+offset*.95f,level(0)).rgb);
        scatter+=near;
    }
    float tracking=sm(90,165,c.right.w);
    float sc=float(output.get_height())/1280.f;
    float3 glow=opticalHalo(highlights,p,step,4.2f*sc)*.064f+
        opticalHalo(highlights,p,step,16.f*sc)*.087f+
        opticalHalo(highlights,p,step,49.f*sc)*.118f+
        opticalHalo(highlights,p,step,126.f*sc)*.073f;
    float3 filtered=mix(base,scatter*.1f,mix(.31f,.063f,tracking));
    float peak=max(base.r,max(base.g,base.b));
    filtered*=1.f-.186f*sm(.56f,1.63f,peak)*tracking;
    filtered+=glow*mix(.65f,1.f,tracking)*float3(1.02f,.996f,.97f);
    filtered.b+=.108f*(float(source.sample(volumeClamp,p+axis*step*2,level(0)).b)-base.b);
    filtered.r+=.089f*(float(source.sample(volumeClamp,p-axis*step*2,level(0)).r)-base.r);
    filtered*=1.f-.78f*radius;
    filtered*=float3(1.018,1.032,1.067);
    filtered=filtered*(1.07f+.041f*sm(.09,.45,filtered.g))-.008f;
    float3 high=max(filtered-.505f,0.f);
    float3 display=min(max(filtered,0.f),.505f)+high/(1.f+high/.495f);
    // Keep part of the original chromaticity through the shoulder.
    float maxChannel=max(filtered.r,max(filtered.g,filtered.b));
    float white=max(display.r,max(display.g,display.b));
    float saturation=.38f*sm(.72f,1.91f,maxChannel)*sm(8.f,3.f,maxChannel);
    display=mix(display,filtered*(white/max(.001f,maxChannel)),saturation);
    display=powr(saturate(display),float3(1.f/2.2f))*1.03f-.016f;
    float grain=hash12(float2(pixel)+float2(index*13.764f,index*7.4f))-.5f;
    display+=grain*.014f;

    output.write(float4(display,1),pixel);
}
