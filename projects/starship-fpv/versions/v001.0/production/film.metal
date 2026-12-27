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
    return high ? normalize(float3(-.58, -.86, -.22)) : normalize(float3(.59, -.84, -.14));
}
kernel void densityMap(uint3 cell [[thread_position_in_grid]], constant int &frame [[buffer(0)]],
                       constant Billow *centers [[buffer(1)]], Grid rng [[texture(0)]],
                       texture3d<half, access::write> field [[texture(1)]], Grid cells [[texture(4)]]) {
    bool high = frame < 0;
    float time = high ? 0.f : float(frame) / 750.f;
    float3 p = originFor(frame) + (float3(cell) + .5f) * 2.f;
    if ((high && (p.x < 402 || p.y > 380)) || (!high && p.y < 474 - time * 230 && p.x > 203)) {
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
float4 steam(float3 eye,float3 ray,float farZ,Grid field,Grid light,Grid cells,constant Cue &c,float j){
    float3 start=float3(271,910,0)+eye.xzy*float3(-1.08,-2.35,.94);
    float3 d=ray.xzy*float3(-1.08,-2.35,.94);
    float3 o=originFor(0);
    float3 t0=(o-start)/(d+float3(1e-7)),t1=(o+2.f*lattice-start)/(d+float3(1e-7));
    float3 low=min(t0,t1), high=max(t0,t1);
    float step=max(0.f,max(low.x,max(low.y,low.z)));
    float stop=min(farZ,min(high.x,min(high.y,high.z)));
    if(step>=stop)return float4(0);
    float rate=length(d);
    step+=j*1.65f/rate;
    float3 col=0;
    float T=1;
    float time=c.right.w/750.f;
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
        float hollow=sm(112,31,length(pos.xy));
        dens*=1-hollow*sm(5,44,pos.z)*.998f;
        float dz=1.55f+sm(4,21,s.x)*1.42f;
        if(dens>1.e-5){
            float bounce=powr(float(light.sample(volumeClamp,uv,level(0)).x),.74f);
            float3 vapor=mix(float3(.206,.169,.135),float3(.973,.782,.519),bounce);
            float3 sand=mix(float3(.152,.086,.047),float3(.595,.309,.124),bounce);
            float3 radiance=mix(vapor,sand,dust)*(.944f+.051f*rip);
            float hot=sm(0,16,c.base.w)*bell(length(pos-c.base.xyz+float3(0,0,22))/28.f);
            radiance+=float3(.86,.329,.079)*hot;
            float opacity=1-exp(-dens*dz);
            col+=radiance*T*opacity;
            T*=1-opacity;
        }
        step+=dz/rate;
    }
    return float4(col,1-T);
}

// Evaluate the shared exhaust law at the closest approach to the tilted engine axis.
// The three central cores are integrated separately near the bells.
float3 jets(float3 eye,float3 ray,float farZ,constant Cue &c,Grid cells) {
    float3 a=-c.axis.xyz, e=eye-c.base.xyz;
    float proj=dot(ray,a), denom=max(.0001f,1-proj*proj);
    float s=(dot(e,a)-dot(e,ray)*proj)/denom;
    float len=c.base.w, w=c.axis.w;
    if(len<.01 || s< -24 || s>len*1.8f+24)return float3(0);
    float t=clamp(s,0.f,len*1.42f);
    float depth=dot(t*a-e,ray);
    if(depth<0 || depth>farZ+8)return float3(0);
    float3 delta=e+ray*depth-t*a;
    float rr=length(delta);
    if(rr>22)return float3(0);
    float frame=c.right.w, flicker=.96f+.13f*noise(float2(frame*.61f,125));
    float3 result=float3(1,.579,.251)*bell(rr/6.75f)*sm(0,12,len)*.104f*sm(-21,-1,s)*sm(9.25,8.85,c.dir.w);
    if(depth>farZ+.4f)return result*.19f;
    float x=dot(delta,normalize(cross(a,ray)));
    float strength=sm(9.22,8.91,c.dir.w);
    float rise=sm(-.23,.19,s);
    float distort=curl(cells,delta*.87f+float3(0,frame*.09f,s*.52f-frame*.46f));
    float lobe=curl(cells,delta*1.75f+float3(0,frame*.24f,s*1.25f-frame*.78f));
    float across=x+(distort+.38f*lobe)*sm(0,8,t)*.84f;
    if(abs(x)<10 && s>-.6f){
        Exhaust core=burn(float2(across,t),1,3,c.dir.w,len,w);
        float fall=sm(1.31,.46,t/max(.2f,len));
        float mixdown=sm(.04,.39,t/max(1.f,len));
        float3 plume=core.flame*mix(float3(.82,.87,1.02),float3(.94,.49,.28),mixdown)+core.aura;
        plume*=mix(.58f,1.f,sm(0.,3.,t));
        float radius=max(.16f,w*.22f+.018f*t);
        float heat=bell(across/radius)*fall*rise;
        float knots=.79f+.53f*cos(t*(3.4f-.022f*t)+3.51f*distort);
        float3 amber=mix(float3(1.61,1.37,1.82),float3(1.6,.53,.092),sm(0,16,t));
        result+=strength*rise*(plume+amber*heat*knots*.93f*sm(.0,2.8,t))*flicker*max(.19f,.85f+1.12f*distort+.71f*lobe);
        result+=strength*float3(.28,.095,.026)*bell(across/(radius*2.65f))*fall*rise;
        for(int i=0;i<3;i++){
            float ang=2.0944f*i+.52f;
            float3 off=world(float3(.81f*cos(ang),.81f*sin(ang),0),3,c,false);
            float3 localEye=e-off;
            float along=(dot(localEye,a)-dot(localEye,ray)*proj)/denom;
            float z=dot(along*a-localEye,ray);
            float r=length(localEye+ray*z-along*a);
            if(z<farZ+.07f)result+=strength*float3(2.46,2.41,3.68)*bell(r/.35f)*sm(-.14,.04,along)*
                sm(10,1,along)*flicker*(.94f+.32f*cos(along*6.f));
        }
    }
    return result;
}
float3 background(float3 eye,float3 dir) {
    float3 base=horizon(dir);
    if(dir.z<0)return seaHaze(eye,dir);
    float2 q=dir.xy/max(.09f,dir.z)*.87f+eye.xy*.00057f;
    q=spin(q,.76f);
    float cloud=turbulence(q*float2(1,1.51)+.62f*turbulence(q*3.9f));
    float detail=turbulence(q*float2(5.2,8.6)+1.47f*cloud);
    float rim=sm(.52,.84,cloud*.7f+detail*.3f);
    float cirrus=sm(.39,.89,.63f*cloud+.37f*detail)*sm(.07,.29,dir.z);
    base=mix(base,float3(.81,.75,.68),cirrus*(.165f+.19f*rim));
    return base;
}
kernel void compose(constant Cue &c [[buffer(0)]],constant int &sampleID [[buffer(1)]],
    texture2d<half,access::read> surface [[texture(0)]],depth2d<float,access::read> depth [[texture(1)]],
    Grid field [[texture(2)]],Grid shadow [[texture(3)]],
    texture2d<half,access::read_write> dst [[texture(4)]],Grid cells [[texture(5)]],
    uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f)/float2(dst.get_width(),dst.get_height());
    float2 q=(uv-.5f)*float2(2*aspect,-2)*c.eye.w;
    float3 d=c.dir.xyz+c.right.xyz*q.x+c.up.xyz*q.y;
    float3 ray=normalize(d), eye=c.eye.xyz;
    float farZ=nearPlane*length(d)/max(1.e-6f,1.f-depth.read(px));
    float4 geometry=float4(surface.read(px));
    float3 col=over(geometry,background(eye,ray));
    float4 air=steam(eye,ray,farZ,field,shadow,cells,c,hash12(float2(px)+float(sampleID)*.24f));
    float3 fire=jets(eye,ray,farZ,c,cells);
    col=over(air,col)+fire*(1-air.w*.8f);
    if(sampleID) col=mix(float3(dst.read(px).xyz),col,1.f/(1+sampleID));
    dst.write(half4(half3(col),1.h),px);
}

typedef texture2d<float,access::sample> Video;
float3 openingSample(Video film,float2 uv,constant Cue &c){
    float2 q=spin((uv-.5f)*float2(540,960),c.crop.w)/c.crop.z;
    float blur=sm(71,99,c.right.w)*.108f;
    float3 sum=0;
    for(int i=0;i<12;i++){
        float2 xy=(c.crop.xy+q*(1+blur*(float(i)/11-.5f)))/float2(540,960);
        sum+=film.sample(volumeClamp,xy,level(0)).rgb;
    }
    return sum/12.f;
}
kernel void openingShot(texture2d<float,access::write> output [[texture(1)]],Video film [[texture(2)]],
                        constant Cue &c [[buffer(0)]],uint2 px [[thread_position_in_grid]]) {
    float2 uv=(float2(px)+.5f)/float2(output.get_width(),output.get_height());
    output.write(float4(openingSample(film,uv,c),1),px);
}
// Integrate highlight spill in linear light, then apply a soft shoulder and slight barrel distortion.
kernel void lens(texture2d<half, access::sample> source [[texture(0)]],
                 texture2d<float, access::write> output [[texture(1)]],Video film [[texture(2)]],
                 constant Cue &c [[buffer(0)]],constant int &index [[buffer(1)]],
                 uint2 pixel [[thread_position_in_grid]]) {
    float2 uv=(float2(pixel)+.5f)/float2(output.get_width(), output.get_height());
    float2 step=1.f/float2(output.get_width(),output.get_height());
    float2 axis=uv-.5f;
    float radius=dot(axis*float2(aspect,1),axis*float2(aspect,1));
    float2 p=uv-axis*sm(99,145,index)*(.063f-.21f*radius);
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
    if(index<104)display=mix(openingSample(film,uv,c),display,sm(95,104,index));
    output.write(float4(display,1),pixel);
}
