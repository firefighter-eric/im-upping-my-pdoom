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
    if (abs(kind)==1 || abs(kind)==2) {
        // Port and starboard rotate around independent world-space pins.
        // Cue slot 40 is reserved for the opening fraction. The TLAS uses
        // matching transforms for camera, sun and indirect rays.
        float side=abs(kind)==1?-1.f:1.f;
        float4 arms=c.ships[39].center;
        float2 pivot=float2(side*7.94f,23.45f);
        if(point)p.xy-=pivot;
        p.xy=spin(p.xy,side*.561f*(kind<0?arms.z:arms.w));
        if(point)p.xy+=pivot+(kind<0?arms.xy:float2(0));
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
    // Amber low-angle light falls off toward a clear blue upper sky.
    float3 low=float3(.485,.264,.092)*exp(-h*6.7f)*powr(sun,5.f);
    return blue+low+float3(.247,.166,.085)*powr(sun,8.f)+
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
// Two overlapping projections of the cylinder avoid a visible meridian.
// Runnels are fixed to the sheet. Only the wet/dry boundary retreats.
float sheetField(float3 p, float2 spacing, float phase) {
    float w=sm(1.1f,3.92f,abs(p.x));
    return mix(noise(p.xz*spacing+phase),noise(p.yz*spacing-phase+11.8f),w);
}
void launchIce(float3 p,float clock,float side,float weld,float resolved,float micro,
               float3 around,float3 along,thread float3 &n,thread float3 &paint,
               thread float &rough,thread float &metal,thread float &broad) {
    float pools=sheetField(p,float2(.42f,.172f),2.91f);
    float mottling=sheetField(p,float2(1.75f,.84f),pools*.78f);
    float drain=sheetField(p,float2(7.54f,.57f),mottling*.41f);
    float crystal=sheetField(p,float2(12.3f,10.2f),pools+drain*.17f);
    float boundary=sm(6.7f,8.4f,p.z)*sm(68.54f,67.22f,p.z)*side;
    float chilled=sm(46.4f,49.6f,p.z+1.8f*pools);
    float ascent=sm(97.f,366.f,clock);
    float level=.58f*pools+.42f*mottling+.22f*(drain-.5f)*resolved+
                .21f*(crystal-.5f)*micro+.072f*chilled-.17f*weld;
    float edge=level-(.365f+.245f*ascent);
    float ice=sm(-.123f,.218f,edge)*boundary*(.88f-.415f*ascent);
    float runoff=boundary*bell((edge+.115f)/.125f)*(.38f+.62f*drain);
    float3 color=float3(.49f,.546f,.62f)*(.938f+.11f*crystal+.08f*mottling);
    paint=mix(paint*float3(.993f,.99f,.984f)*(1.f-.126f*runoff),color,ice);
    // Warm rolled steel, a polished wet border, then granular dielectric ice.
    rough=mix(max(.147f,rough-.066f*runoff),.386f+.14f*crystal,ice);
    metal=mix(metal,.055f,ice);
    broad=mix(broad,1.f,ice);
    n=normalize(n+resolved*(ice+.37f*runoff)*
                (around*(drain-.5f)*.12f+along*(crystal-.5f)*.092f));
}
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
    float micro=sm(.116,.027,pixel);
    float bevel=0.f;
    if(family>=1 && family<=7) {
        bool upper=type==2 || (type==1 && v.local.z>=72.3f);
        float z=v.local.z-((type==1 && upper)?72.3f:0.f);
        float radius=length(v.local.xy);
        float arc=atan2(v.local.y,v.local.x)*4.5f;
        float2 skin=float2(arc,z);
        float course=upper?(z-9.451f)/1.84194f:(z-8.035f)/1.855657f;
        float row=floor(course);
        float delta=fract(course+.5f)-.5f;
        float band=hash12(float2(row,upper?32:9))-.5f;
        float side=sm(.65f,.985f,length(cross(n,axis)));
        // Signed distances in metres to the ring and the staggered axial
        // butt joint. Angular distance wraps continuously past atan2's seam.
        float da=(arc/4.5f+M_PI_F)/(2*M_PI_F);
        float joinAt=hash12(float2(row,upper?91:34));
        float axial=(fract(da-joinAt+.5f)-.5f)*28.274334f;
        float heatLine=min(abs(axial),abs(delta)*1.85f);
        float closeSkin=sm(4.38,4.49,radius)*sm(4.67,4.52,radius)*side*resolved;
        float haz=bell(heatLine/.095f)*closeSkin;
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
            // Slight oil-canning between welds catches a different part of
            // the sky with every plate. Keep the reflection continuous.
            float rollWave=sin(arc*(18.f/4.5f)+3.5f*band+1.6f*dents+z*.193f);
            float ripple2=sin(arc*(51.f/4.5f)+2.1f*patch+z*1.27f);
            float heatPull=axial*16.f*bell(axial*13.f);
            twist+=closeSkin*(.019f*rollWave+.015f*ripple2+.16f*heatPull);
            slope+=closeSkin*(.033f*rollWave+.083f*roll+.04f*scuff+.015f*grit*micro);
            n=normalize(n+(around*twist+along*slope)*broadside);
            float heat=weld*(.72f+.38f*runs);
            paint*=float3(1.f,.995f,.983f)*(.981f+.158f*band+.169f*patch+
                .132f*resolved*runs+.095f*micro*brush+.045f*rollWave*closeSkin);
            paint*=1.f-heat*float3(.07,.108,.153);
            paint*=mix(float3(1),float3(.90,.79,.65)+.10f*scuff,haz);
            paint*=1.f-.09f*closeSkin*bell((heatLine-.109f)/.040f)*float3(1,.67,.32);
            float soot=sm(upper?5.f:14.f,upper?1.f:3.f,z)*(.42f+.39f*patch+.56f*runs);
            if(type!=1)paint*=1.f-soot*float3(.46,.53,.60);
            if(family==1) {
                metal=max(.925f,metal);
                rough=clamp(rough*.79f+.083f*band+.112f*patch+.072f*runs*resolved+
                            .069f*heat+.044f*micro*brush+
                            warp*(.027f*scuff+.022f*roll+.024f*seam),.154f,.4f);
                broad=mix(1.f,1.33f,broadside);
                rough+=.045f*haz+.049f*soot;
                if(!upper){
                    float skinEdge=sm(4.361f,4.469f,radius)*sm(4.64f,4.53f,radius)*broadside;
                    rough+=.015f*closeSkin*rollWave;
                    paint*=mix(float3(1.f),float3(1.023f,1.016f,1.006f),skinEdge);
                    if(type==1 && skinEdge>.001f && z>6.68f && z<68.55f)
                        launchIce(v.local,c.right.w,skinEdge,weld,resolved,micro,around,along,n,paint,rough,metal,broad);
                }
            } else {
                rough=clamp(rough+.086f*patch+.084f*micro*grit,.29f,.65f);
            }
        } else if(family==3){
            // White cryogenic coating. Patchy thin regions expose dull, wet steel.
            float thickness=turbulence(skin*float2(.34,.7)+patch*.56f)+
                patch*.41f+.29f*runs*resolved+.22f*grit*micro-.17f*weld;
            float ice=sm(.185,.63,thickness+.09f*runs+.08f*patch-.085f*haz);
            float wet=(1.f-ice)*(.71f+.19f*sm(.6,.28,paint.x));
            n=normalize(n+around*(.06f*runs+.081f*grit)*resolved+along*(.04f*brush+.05f*patch));
            paint=mix(paint*float3(.971,.99,1.02),float3(.29,.359,.41),wet);
            paint*=.985f+.19f*patch+.156f*micro*grit-.16f*haz;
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
                paint=mix(paint*float3(3.45,3.03,2.36),sqrt(paint)*.44f,pale);
                float2 hex=abs(v.tile.xy);
                float wall=max(hex.x,dot(hex,float2(.5f,.8660254f)))/.8660254f;
                bevel=sm(.73,.99,wall)*sm(.133,.025,pixel);
                paint*=(1.f+.4f*soot+.66f*v.tile.z)*(1.f-.33f*bevel);
                n=normalize(n+around*(.043f*runs+.035f*grit)*resolved+along*.043f*soot);
                rough=clamp(rough+.14f*soot+.12f*v.tile.z,.50f,.88f);
            } else {
                paint*=.60f;
                rough=.9f;
            }
            metal=.025f;
        } else if(family==6){
            paint*=1.28f+.2f*patch;
            rough=clamp(rough*.88f+.13f*runs,.31f,.72f);
        } else if(family==7){
            float heat=sm(3.27f,.18f,z+patch*.47f);
            float banding=.5f+.5f*sin(6.36f*z+.88f*runs);
            paint*=1.f+float3(.26,.16,.09)*patch;
            paint*=mix(float3(1),mix(float3(.62,.42,.28),float3(.45,.49,.64),banding),heat*.75f);
            rough=clamp(rough+.074f*runs*resolved-.054f*heat,.18f,.62f);
        }
    } else if(family>=202) {
        float arc=atan2(v.local.y,v.local.x)*4.5f;
        float2 uv=float2(arc,v.local.z);
        float wear=noise(uv*float2(6.1f,3.2f))-.5f;
        float grainLine=noise(uv*float2(14.f,21.f))-.5f;
        if(family==202) {
            // Charred ceramic chamfers. Glancing light reveals the edge.
            paint*=.61f+.34f*wear;
            rough=.81f;
        }else if(family==203) {
            float ridge=sin(arc*(245.f/4.5f)+wear*1.3f);
            n=normalize(n+around*(.026f*ridge+.041f*wear)*resolved);
            rough+=.088f+.07f*wear+.048f*grainLine*micro;
            paint*=.99f+.11f*wear+.052f*ridge*resolved;
            broad=1.19f;
        }else{
            paint*=.98f+.17f*wear+.09f*grainLine*micro;
            rough+=.095f*wear;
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
        // Resolve small capillary waves in the wet flats. Keep the authored
        // channels and shoreline, but break up the sheet-like sun reflection.
        float water=sm(.71f,.41f,t.a);
        if(water>.001f) {
            float2 uv=spin(v.pos.xy,.63f);
            float chop=noise(uv*float2(.24f,1.74f))-.5f;
            float swell=noise(uv*float2(.13f,.43f))-.5f;
            float wind=turbulence(uv*float2(.026f,.11f))-.5f;
            float2 wave=spin(float2(swell*.075f,chop*.135f+wind*.095f),-.63f);
            n=normalize(n+water*float3(wave,0.f));
            rough=mix(rough,.57f+.15f*wind+.048f*chop,water);
            paint*=1.f+water*(.19f*wind+.066f*chop);
        }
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
