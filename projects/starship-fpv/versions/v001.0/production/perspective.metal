// One exposure in world space. All projection and shadow passes use the same transform.
struct Cue { float4 eye, right, up, dir, base, axis, crop; };
struct Vertex { packed_float3 p, n, albedo; float metal, rough; };
struct Projected {
    float4 clip [[position]];
    float3 n, albedo, pos, local;
    float3 material;
};
constant float3 keyDir = float3(-.66918f,-.49308f,.55592f);
constant float aspect = 9.f/16.f;
constant float nearPlane = .16f;
float3 world(float3 p, int kind, constant Cue &c, bool point) {
    if (kind==3) {
        float3 v = float3(-c.axis.y,c.axis.x,0);
        p = p + cross(v,p) + cross(v,cross(v,p))/(1+c.axis.z);
        if (point) p+=c.base.xyz;
    } else if (kind==1 || kind==2) {
        float signX=kind==1?-1.f:1.f;
        float2 pivot=point ? float2(7.94f*signX,23.45f) : float2(0);
        p.xy=pivot+spin(p.xy-pivot,signX*c.up.w);
    }
    return p;
}
float3 lightSpace(float3 p) {
    float3 right=normalize(cross(float3(0,0,1),keyDir));
    float3 top=cross(keyDir,right);
    float3 q=p-float3(0,0,76);
    return float3(dot(q,right)/174.f, dot(q,top)/174.f,.5f-dot(q,keyDir)/700.f);
}
vertex float4 sunProject(uint id [[vertex_id]],const device Vertex *mesh [[buffer(0)]],
                         constant Cue &c [[buffer(1)]],constant int &kind [[buffer(2)]]) {
    return float4(lightSpace(world(mesh[id].p,kind,c,true)),1);
}
vertex Projected project(uint id [[vertex_id]], const device Vertex *mesh [[buffer(0)]],
                         constant Cue &c [[buffer(1)]],constant int &kind [[buffer(2)]]) {
    Vertex v=mesh[id];
    Projected o;
    o.pos=world(v.p,kind,c,true);
    float3 d=o.pos-c.eye.xyz;
    float z=dot(d,c.dir.xyz);
    o.clip=float4(dot(d,c.right.xyz)/(c.eye.w*aspect),dot(d,c.up.xyz)/c.eye.w,z-nearPlane,z);
    o.n=world(v.n,kind,c,false);
    o.material=float3(v.metal,v.rough,float(kind));
    o.albedo=v.albedo;
    o.local=v.p;
    return o;
}
float visibility(depth2d<float> map,float3 p,float3 n) {
    constexpr sampler pcf(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);
    float3 q=lightSpace(p+n*.098f);
    float2 uv=.5f+float2(.5,-.5)*q.xy;
    float res=0;
    for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++)
        res+=map.sample_compare(pcf,uv+float2(x,y)*.00021f,q.z-.000062f);
    return mix(1.f,res/9.f,sm(1,.91,max(abs(q.x),abs(q.y))));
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
    float mist=1-exp(-.00064f*eye.z/max(.001f,-dir.z));
    return mix(sea,horizon(dir),mist);
}
fragment half4 surface(Projected v [[stage_in]], constant Cue &c [[buffer(1)]],
                       depth2d<float> map [[texture(0)]], texture2d<float> land [[texture(1)]]) {
    constexpr sampler terrain(coord::normalized,address::repeat,filter::linear,mip_filter::linear,max_anisotropy(4));
    float3 ray=c.eye.xyz-v.pos;
    float range=length(ray);
    float3 view=ray/range;
    float3 n=normalize(v.n);
    if(dot(view,n)<0) n=-n;
    float3 paint=max(v.albedo,.003f);
    float metal=v.material.x, rough=max(.16f,v.material.y);
    int kind=int(round(v.material.z));
    bool b23=kind==3, coast=v.albedo.z<0;
    if(coast) {
        float4 t=land.sample(terrain,v.albedo.xy);
        paint=toLinear(t.rgb);rough=t.a;
    }
    float3 h=normalize(view+keyDir),r=reflect(-view,n);
    float nv=saturate(dot(view,n)),nl=saturate(dot(n,keyDir)),nh=saturate(dot(n,h));
    float visibilitySun=visibility(map,v.pos,n);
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
    ambient+=sky*mix(f0,float3(1),powr(1-nv,5.f))*(1-.29f*rough);
    float3 color=lit+ambient;
    if (b23) {
        // Original Flight 16 return tone retained as a contribution to the metal.
        float3 side=normalize(cross(float3(0,0,1),view)+float3(.0001,0,0));
        float3 vn=float3(dot(n,side),dot(n,cross(view,side)),nv);
        float3 pass=lighting(vn,float4(metal,rough,1,3),paint,v.local,c.dir.w).rgb;
        color=mix(color,pass*(.42f+.58f*visibilitySun),.19f);
        float steelBand=noise(float2(floor(v.local.z/.93f),11));
        float2 skin=float2(atan2(v.local.y,v.local.x),v.local.z);
        float brush=noise(skin*float2(38,4))+noise(skin*float2(15,32))-.97f;
        color*=.91f+.15f*steelBand+.022f*noise(float2(v.local.z*59,0))+.081f*brush;
        float glint=bell((r.x+.24f+brush*.025f)*5.f)+.51f*bell((r.x-.38f)*9.f);
        color+=glint*metal*float3(.16,.164,.173)*sm(3,7,v.local.z)*sm(.0,-.36,r.z)*sm(.06,.32,nv);
        if (v.local.z<1.05f && length(v.local.xy)>1.6f)color*=.53f+.41f*sm(.14,.85,nl);
    }
    float3 toFire=c.base.xyz-c.axis.xyz*4-v.pos;
    float burner=sm(.0,4.,c.base.w)*sm(9.3,8.72,c.dir.w);
    float fire=burner*(.13f+.87f*saturate(dot(n,normalize(toFire))))*40.f/(19.f+dot(toFire,toFire));
    color+=fire*float3(1.35,.79,.41)*(.35f+paint);
    if(kind==4 && !coast)color*=.85f+.15f*noise(v.pos.xy*.94f);
    float haze=1.f-exp(-range*(coast?.00063f:.00044f));
    color=mix(color,horizon(-view),haze);
    if (kind==4) {
        float2 tile=v.pos.xy-float2(-3846.847,-1263.34);
        float2 edge=float2(dot(tile,float2(.8021,.5972)),dot(tile,float2(.5972,-.8021)));
        float2 dist=min(edge,float2(5440,2688)-edge);
        color=mix(seaHaze(c.eye.xyz,-view),color,sm(15,405,min(dist.x,dist.y)));
    }
    return half4(half3(min(color,float3(8))),1.h);
}
