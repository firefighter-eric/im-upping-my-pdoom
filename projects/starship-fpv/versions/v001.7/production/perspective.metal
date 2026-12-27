// Camera, emitter, and visibility rays share the same scene geometry in metres.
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
        // Cue slot 40 is reserved for the opening fraction. The TLAS uses
        // matching transforms for camera, sun and indirect rays.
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
// __SCENE__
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

struct Layer {
    float3 n, ng, tangent, diffuse, f0;
    float ax, ay;
};
Layer coating(SurfacePoint v,float3 view,float range,constant Cue &c,texture2d<float> land) {
    constexpr sampler terrain(coord::normalized,address::repeat,filter::linear,mip_filter::linear);
    float3 n=v.n*rsqrt(max(.000001f,dot(v.n,v.n)));
    if(dot(view,n)<0) n=-n;
    float3 paint=max(v.albedo,.003f);
    float metal=saturate(v.metal), rough=clamp(v.rough,.23f,1.f);
    int kind=v.kind;
    int type=kind>=6 ? int(c.ships[kind-6].axis.w):0;
    bool coast=v.albedo.z<0;
    if (kind==5)paint*=.72f+.39f*noise(v.local.xy*48.f);
    if(kind>=6 && v.local.z<1.f)paint*=.77f;
    int family=v.family;
    float broad=1.f, grain=0.f;
    float3 axis=float3(0,0,1);
    if(kind>=6)axis=c.ships[kind-6].axis.xyz;
    float3 around=cross(axis,n);
    around=normalize(around+float3(.00001,.00003,0));
    float3 along=cross(n,around);
    float scale=kind>=6?c.ships[kind-6].base.w:1.f;
    // Limit structure to frequencies resolved by this pixel. The pattern rides
    // with the body through the flip and is stable across all shutter samples.
    float pixel=range*c.eye.w*(2.f/1280.f)/scale;
    float resolved=sm(.19,.032,pixel);
    float micro=sm(.071,.014,pixel);
    float bevel=0.f;
    if(family>=1 && family<=7) {
        bool upper=type==2 || (type==1 && v.local.z>=72.3f);
        float z=v.local.z-((type==1 && upper)?72.3f:0.f);
        float radius=length(v.local.xy);
        float arc=atan2(v.local.y,v.local.x)*4.5f;
        float2 skin=float2(arc,z);
        float course=upper?(z-9.442f)/1.84185f:(z-8.026f)/1.85576f;
        float row=floor(course);
        float delta=fract(course+.5f)-.5f;
        float band=hash12(float2(row,upper?32:9))-.5f;
        float weld=bell(delta*18.f)*sm(4.15,4.48,radius);
        float patch=turbulence(skin*float2(.73,.54))-.5f;
        float runs=noise(skin*float2(8,.93))-.5f;
        float brush=noise(skin*float2(.72,27))-.5f;
        float grit=noise(skin*float2(31,17))-.5f;
        float broadside=sm(.62f,.96f,length(cross(n,axis)));
        if(family==1 || family==2){
            // Cold rolled sheet: slow deformations at metre scale, tighter
            // vertical rippling and an axial change of slope at a real weld.
            float dents=noise(skin*float2(1.8,1.1))-.5f;
            float ripple=noise(skin*float2(3.8,2.67))-.5f;
            float join=delta*15.f*bell(12.f*delta);
            float twist=patch*.074f+dents*.049f+(runs*.032f+ripple*.025f)*resolved;
            float slope=.039f*ripple+.035f*band+.031f*patch+
                .024f*sin(course*2.f*M_PI_F)+join*.105f+.034f*brush*micro;
            // Coherent cold-work ripples, not view-dependent speckle. Weld
            // shrinkage changes the surface slope on both sides of the rings.
            float pull=delta*17.f+resolved*.13f*runs;
            float seam=bell(pull);
            float roll=noise(skin*float2(2.13,5.1)+dents*.31f)-.5f;
            float scuff=noise(skin*float2(11.4,1.61)+runs*.21f)-.5f;
            float warp=sm(4.18,4.46,radius)*resolved;
            slope+=warp*(.021f*roll+.055f*pull*seam*(1.f+.66f*dents));
            twist+=warp*(.014f*scuff+.019f*seam*runs);
            n=normalize(n+(around*twist+along*slope)*broadside);
            float heat=weld*(.72f+.38f*runs);
            paint*=float3(1.f,.993f,.975f)*(.998f+.107f*band+.098f*patch+
                .085f*resolved*runs+.061f*micro*brush);
            paint*=1.f-heat*float3(.07,.108,.153);
            if(family==1) {
                metal=max(.925f,metal);
                rough=clamp(rough*.81f+.061f*band+.101f*patch+.064f*runs*resolved+
                            .069f*heat+.044f*micro*brush+
                            warp*(.027f*scuff+.022f*roll+.024f*seam),.154f,.4f);
                broad=mix(1.f,1.56f,broadside);
            } else {
                rough=clamp(rough+.086f*patch+.084f*micro*grit,.29f,.65f);
            }
        } else if(family==3){
            // White cryogenic coating. Patchy thin regions expose dull, wet steel.
            float thickness=turbulence(skin*float2(.34,.7)+patch*.56f)+
                patch*.41f+.29f*runs*resolved+.22f*grit*micro-.17f*weld;
            float ice=sm(.15,.62,thickness);
            float wet=(1.f-ice)*(.61f+.27f*sm(.6,.28,paint.x));
            n=normalize(n+around*(.06f*runs+.081f*grit)*resolved+along*(.04f*brush+.05f*patch));
            paint=mix(paint*float3(.971,.99,1.02),float3(.335,.408,.47),wet);
            paint*=.97f+.105f*patch+.077f*micro*grit;
            metal=mix(metal,.83f,wet);
            rough=mix(rough,.255f,wet)+.04f*grit*micro;
        } else if(family==4 || family==5){
            // Individual ceramic faces and black seals are real geometry.
            // Retain the authored repair flecks; avoid a second grid on top.
            float soot=patch*.66f+.31f*runs+.27f*grit*micro;
            if(family==4) {
                float pale=sm(.036,.24,paint.x);
                // Preserve variation within the shadow-side ceramic after
                // the lens toe, without adding unoccluded light to the TPS.
                paint=mix(paint*float3(2.65,2.44,2.01),sqrt(paint)*.42f,pale);
                float2 hex=abs(v.tile.xy);
                float wall=max(hex.x,dot(hex,float2(.5f,.8660254f)))/.8660254f;
                bevel=sm(.70,.98,wall)*sm(.133,.025,pixel);
                paint*=(1.f+.42f*soot+.56f*v.tile.z)*(1.f-.34f*bevel);
                n=normalize(n+around*(.09f*runs+.06f*grit)*resolved+along*.072f*soot);
                rough=clamp(rough+.14f*soot+.072f*v.tile.z,.52f,.86f);
            } else {
                paint*=.60f;
                rough=.9f;
            }
            metal=.025f;
        } else if(family==7){
            paint*=1.f+float3(.26,.16,.09)*patch;
            rough+=.074f*runs*resolved;
        }
    } else if(family==8 || family==9) {
        float2 panel=float2(v.local.x+.81f*v.local.y,v.local.z+.31f*v.local.y);
        float mottling=turbulence(panel*2.8f)-.5f;
        float weather=noise(panel*float2(8.1,1.02))-.5f;
        grain=(mottling+.44f*weather)*resolved;
        paint*=1.f+grain*.3f;
        if(family==9){
            metal*=.56f;
            paint*=mix(float3(.86,.89,.96),float3(1.29,.89,.62),sm(.17,.58,grain));
            rough+=.095f;
        } else {
            n=normalize(n+.04f*grain*along);
            rough-=.042f;
        }
        rough+=.097f*grain;
    }
    if(coast) {
        float4 t=land.sample(terrain,v.albedo.xy,level(clamp(log2(max(1.f,.0011f*range)),0.f,10.f)));
        paint=toLinear(t.rgb);rough=t.a;
    }
    float3 ng=dot(view,v.ng)<0?-v.ng:v.ng;
    // Split BRDF parameters are shared by primary and all subsequent hits.
    if(dot(n,ng)<.05f)n=ng;
    if(dot(n,view)<.001f)n=ng;
    float3 t=cross(axis,n);
    t=dot(t,t)<1.e-5f ? normalize(cross(float3(1,0,0),n)) : normalize(t);
    rough=clamp(rough,.135f,.99f);
    return Layer{n,ng,t,paint*(1.f-metal),mix(float3(.04f),paint,metal),
                 rough*rough/broad,rough*rough*broad};
}
