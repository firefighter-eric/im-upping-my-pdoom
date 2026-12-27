// One exposure in world space. All projection and shadow passes use the same transform.
struct Exposure {
    float4 base;   // xyz, scale
    float4 orient; // local to world, xyzw
    float4 axis;   // unit vector, kind
    float4 fx;     // time, length, diameter, intensity
    float4 center; // mid point, lower bound on distance
};
struct Cue { float4 eye, right, up, dir, focus; Exposure ships[40]; };
constant float3 across = float3(.75470958f,-.65605903f,0);
constant float3 forward = float3(.65605903f,.75470958f,0);
float3 rotateBody(float4 q,float3 p) {
    return p+2*cross(q.xyz,cross(q.xyz,p)+q.w*p);
}
struct Vertex { packed_float3 p, n, albedo; float metal, rough; };
struct Projected {
    float4 clip [[position]];
    float3 n [[centroid_perspective]];
    float3 albedo [[centroid_perspective]];
    float3 pos [[centroid_perspective]];
    float3 local [[centroid_perspective]];
    float3 material [[flat]];
};
constant float3 keyDir = float3(-0.86124166,0.20111677,0.46670638);
constant float aspect = 9.f/16.f;
constant float nearPlane = .16f;
float3 world(float3 p, int kind, constant Cue &c, bool point) {
    if (kind>=6) {
        constant Exposure &e=c.ships[kind-6];
        p=rotateBody(e.orient,p);
        return point?p*e.base.w+e.base.xyz:p;
    }
    if (kind==1 || kind==2) {
        // Port and starboard rotate around independent world-space pins.
        // Cue slot 40 is reserved for the opening fraction. Both sunlight
        // and camera rasterisation call this transform.
        float side=kind==1?-1.f:1.f;
        float2 pivot=float2(side*7.94f,23.45f);
        if(point)p.xy-=pivot;
        p.xy=spin(p.xy,side*.561f*c.ships[39].center.w);
        if(point)p.xy+=pivot;
    }
    if (kind==5) {
        p=across*p.x+forward*p.y+float3(0,0,p.z);
        if(point)p+=-784.f*forward+float3(0,0,.83);
    }
    return p;
}
float3 lightSpace(float3 p,float3 focus) {
    float3 right=normalize(cross(float3(0,0,1),keyDir));
    float3 top=cross(keyDir,right);
    float3 q=p-focus;
    return float3(dot(q,right)/123.f, dot(q,top)/123.f,.5f-dot(q,keyDir)/540.f);
}
vertex float4 sunProject(uint id [[vertex_id]],const device Vertex *mesh [[buffer(0)]],
                         constant Cue &c [[buffer(1)]],constant int &kind [[buffer(2)]]) {
    return float4(lightSpace(world(mesh[id].p,kind,c,true),c.focus.xyz),1);
}
vertex Projected project(uint id [[vertex_id]], const device Vertex *mesh [[buffer(0)]],
                         constant Cue &c [[buffer(1)]],constant int &kind [[buffer(2)]]) {
    Vertex v=mesh[id];
    Projected o;
    o.pos=world(v.p,kind,c,true);
    float3 d=o.pos-c.eye.xyz;
    float z=dot(d,c.dir.xyz);
    o.clip=float4((dot(d,c.right.xyz)-z*c.dir.w)/(c.eye.w*aspect),(dot(d,c.up.xyz)-z*c.up.w)/c.eye.w,z-nearPlane,z);
    o.n=world(v.n,kind,c,false);
    o.material=float3(v.metal,v.rough,float(kind));
    o.albedo=v.albedo;
    o.local=v.p;
    return o;
}
float visibility(depth2d<float> map,float3 p,float3 n,float3 focus) {
    constexpr sampler pcf(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);
    float3 q=lightSpace(p+n*.067f,focus);
    float edge=max(max(abs(q.x),abs(q.y)),abs(2*q.z-1));
    if(edge>=1.f)return 1.f;
    float2 uv=.5f+float2(.5,-.5)*q.xy;
    float res=0;
    for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++)
        res+=map.sample_compare(pcf,uv+float2(x,y)*.00021f,q.z-.000062f);
    return mix(1.f,res/9.f,sm(1,.80,edge));
}
float3 horizon(float3 v) {
    float h=saturate(v.z);
    float3 blue=skyline(float2(267,934-1180*min(.74f,h)));
    float sun=max(0.f,dot(keyDir,v));
    return blue+float3(.37,.255,.138)*powr(sun,7.f)+
        float3(.17,.126,.086)*exp(-h*9.f)+float3(1,.76,.42)*(powr(sun,350.f)*1.9f+sm(.99993,.99998,sun)*16);
}
// The original coastal study has a finite rectangular base. Extend it into
// a hazy ocean and feather the last few hundred metres in its own rotated axes.
float3 seaHaze(float3 eye,float3 dir) {
    float2 tile=eye.xy+dir.xy*eye.z/max(.001f,-dir.z);
    float3 sea=float3(.039,.137,.186)+.024f*noise(tile*float2(.011,.077));
    float mist=1-exp(-.00045f*eye.z/max(.001f,-dir.z));
    return mix(sea,horizon(dir),mist);
}
fragment half4 surface(Projected v [[stage_in]], constant Cue &c [[buffer(1)]],
                       depth2d<float> map [[texture(0)]], texture2d<float> land [[texture(1)]]) {
    constexpr sampler terrain(coord::normalized,address::repeat,filter::linear,mip_filter::linear,max_anisotropy(4));
    float3 ray=c.eye.xyz-v.pos;
    float range=length(ray);
    float3 view=ray/range;
    float3 n=v.n*rsqrt(max(.000001f,dot(v.n,v.n)));
    if(dot(view,n)<0) n=-n;
    float3 paint=max(v.albedo,.003f);
    float metal=saturate(v.material.x), rough=clamp(v.material.y,.23f,1.f);
    int kind=int(round(v.material.z));
    int type=kind>=6 ? int(c.ships[kind-6].axis.w):0;
    bool b23=type==3, coast=v.albedo.z<0;
    if (kind==5)paint*=.72f+.39f*noise(v.local.xy*48.f);
    if(kind>=6 && v.local.z<1.f)paint*=.77f;
    if(kind>=6 && metal>.4) {
        // Sheet waviness on the rolled steel, continuous in the model frame.
        float2 uv=float2(atan2(v.local.y,v.local.x),v.local.z);
        float dent=.018f*noise(uv*float2(12,5))+.016f*noise(uv*float2(36,1.5))-.017f;
        n=normalize(n+dent*c.ships[kind-6].axis.xyz);
    }
    if(coast) {
        float4 t=land.sample(terrain,v.albedo.xy);
        paint=toLinear(t.rgb);rough=t.a;
    }
    float3 h=normalize(view+keyDir),r=reflect(-view,n);
    float nv=saturate(dot(view,n)),nl=saturate(dot(n,keyDir)),nh=saturate(dot(n,h));
    float visibilitySun=visibility(map,v.pos,n,c.focus.xyz);
    float3 f0=mix(float3(.04),paint,metal);
    float3 F=mix(f0,float3(1),powr(1-saturate(dot(view,h)),5.f));
    float a2=sq(sq(rough)), k=sq(1+rough)*.125f;
    float D=a2/max(.000001f,PI16*sq(nh*nh*(a2-1)+1));
    float vis=.25f/((nv*(1-k)+k)*(nl*(1-k)+k));
    float3 lit=(paint*(1-metal)/PI16+F*D*vis)*nl*float3(3.82,3.01,2.18)*visibilitySun;
    float3 sky=mix(float3(.118,.093,.077),float3(.095,.195,.385),sm(-.18,.22,r.z));
    sky+=float3(.84,.68,.49)*bell((r.z-.045)*(6.9f-rough*4));
    sky+=float3(1.42,.97,.52)*powr(saturate(dot(r,keyDir)),9.f);
    sky*=.71f+.29f*visibilitySun;
    float3 ambient=paint*(1-metal)*(.735f+n.z*.265f)*float3(.245,.302,.395);
    ambient+=sky*mix(f0,max(f0,float3(sq(1-rough))),powr(1-nv,5.f))*(1-.29f*rough);
    float3 color=lit+ambient;
    if(kind==5)color*=.70f;
    if (kind>=6) {
        // Original Flight 16 return tone retained as a contribution to the metal.
        float3 side=normalize(cross(float3(0,0,1),view)+float3(.0001,0,0));
        float3 vn=float3(dot(n,side),dot(n,cross(view,side)),nv);
        float3 pass=lighting(vn,float4(metal,rough,1,type),paint,v.local,c.ships[kind-6].fx.x).rgb;
        color=mix(color,pass*(.42f+.58f*visibilitySun),.19f);
        float steelBand=noise(float2(floor(v.local.z/.93f),11));
        float2 skin=float2(atan2(v.local.y,v.local.x),v.local.z);
        float brush=noise(skin*float2(38,4))+noise(skin*float2(15,32))-.97f;
        color*=.91f+.15f*steelBand+.022f*noise(float2(v.local.z*59,0))+.081f*brush;
        float glint=bell((r.x+.24f+brush*.025f)*5.f)+.51f*bell((r.x-.38f)*9.f);
        color+=glint*metal*float3(.16,.164,.173)*sm(3,7,v.local.z)*sm(.0,-.36,r.z)*sm(.06,.32,nv);
        if (v.local.z<1.05f && length(v.local.xy)>1.6f)color*=.53f+.41f*sm(.14,.85,nl);
    }
    // Indirect exhaust light on bells, adjacent exposures and fins.
    if(kind>=6) {
        constant Exposure &s=c.ships[kind-6];
        float3 toFire=s.base.xyz-s.axis.xyz*3.1f*s.base.w-v.pos;
        float k=sm(.04,3.,s.fx.y)*s.fx.w;
        float glow=k*(.19f+.81f*saturate(dot(n,normalize(toFire))))*44.f/
                   (16.f+dot(toFire,toFire)/sq(s.base.w));
        float3 temperature=b23?float3(1.6,.71,.22):float3(1.74,.74,.43);
        color+=glow*temperature*(.32f+paint);
        // Warm grazing light from the exhaust where it clears the engine skirt.
        color+=float3(1.15,.36,.095)*k*exp(-max(0.f,v.local.z)*.17f)
                *(.09f+.43f*sq(1.f-nv))*(.45f+.56f*metal);
        float3 lower=mix(float3(.136,.164,.17),float3(.58,.32,.16),sm(.2,.8,noise(r.xy*6.1f)));
        color+=lower*f0*(.3f+.63f*metal)*sm(.025,-.51,r.z);
        float rim=powr(1.f-nv,3.3f)*(.09f+.42f*nl);
        color+=rim*float3(.65,.77,.98);
        // Seal edges and tile flecks are sub-pixel during the fast bank.
        // Give the rough ceramic a soft response even when viewed edge-on.
        if((type==2 || (type==1 && v.local.z>72.3f)) && metal<.235f && rough>.49f && paint.x<.63f) {
            float3 charcoal=mix(paint,float3(.054,.061,.078),sm(.03,.19,paint.x)*.87f);
            float3 heatshield=charcoal*(float3(.54,.62,.78)+nl*float3(.99,.76,.58)*visibilitySun)
                +float3(.034,.047,.078)*sq(1-nv);
            // Edge light and a restrained reflected sky gradient keep the
            // shaded TPS and flap profile legible as the sun goes behind it.
            float bounce=sm(-.38,.52,r.z)*(.45f+.55f*sm(-.1,.85,dot(n,-keyDir)));
            float grazing=powr(1-nv,3.8f)*sm(-.15,.45,dot(view,-keyDir));
            heatshield+=float3(.017,.024,.039)*bounce+float3(.25,.225,.205)*grazing;
            // Pale concrete and bright steam below the rails fill the dark face.
            float pad=sm(230,119,v.pos.z)*sm(165,32,range);
            heatshield+=float3(.058,.056,.052)*pad*(.36f+.64f*nv)*(.88f+.12f*noise(float2(floor(v.local.z/1.2f),11)));
            color=mix(heatshield,min(color,.13f),.16f);
        }
    }

    if(kind==4 && !coast)color*=.85f+.15f*noise(v.pos.xy*.94f);
    float haze=1.f-exp(-range*(coast?.00063f:(kind>=6?.000114f:.00025f)));
    color=mix(color,horizon(-view),haze);
    if (kind==4) {
        float2 tile=v.pos.xy-float2(-3846.847,-1263.34);
        float2 edge=float2(dot(tile,float2(.8021,.5972)),dot(tile,float2(.5972,-.8021)));
        float2 dist=min(edge,float2(5440,2688)-edge);
        color=mix(seaHaze(c.eye.xyz,-view),color,sm(15,405,min(dist.x,dist.y)));
    }
    return half4(half3(clamp(color,.0f,3.8f)),1.h);
}
