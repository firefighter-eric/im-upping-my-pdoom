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
    float2 finish [[centroid_perspective]];
    float3 tile [[centroid_perspective]];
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
                         constant Cue &c [[buffer(1)]],constant int &kind [[buffer(2)]],
                         const device uchar2 *details [[buffer(3)]]) {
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
    uchar2 props=details[id];
    o.finish=float2(props)*float2(1,1.f/255.f);
    o.tile=float3(0);
    if(props.x>=10) {
        int key=int(props.x)-10;
        float a=(float(key%6)+.5f)*(M_PI_F/3.f);
        o.finish.x=4.f;
        o.tile=float3(cos(a),sin(a),float(key/6)/31.f-.5f);
    }
    return o;
}
float visibility(depth2d<float> map,float3 p,float3 n,float3 focus) {
    constexpr sampler pcf(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::less_equal);
    float3 q=lightSpace(p+n*.041f,focus);
    float edge=max(max(abs(q.x),abs(q.y)),abs(2*q.z-1));
    if(edge>=1.f)return 1.f;
    float2 uv=.5f+float2(.5,-.5)*q.xy;
    float res=0;
    for(int y=-1;y<=1;y++) for(int x=-1;x<=1;x++)
        res+=map.sample_compare(pcf,uv+float2(x,y)*.00021f,q.z-.000034f);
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
                       depth2d<float> map [[texture(0)]], texture2d<float> land [[texture(1)]],
                       texture2d<half> env [[texture(2)]]) {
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
    int family=int(round(v.finish.x));
    float ao=saturate(v.finish.y), broad=1.f, grain=0.f;
    float3 outward=n, axis=float3(0,0,1);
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
            n=normalize(n+(around*twist+along*slope)*broadside);
            float heat=weld*(.72f+.38f*runs);
            paint*=float3(1.f,.993f,.975f)*(.998f+.107f*band+.098f*patch+
                .085f*resolved*runs+.061f*micro*brush);
            paint*=1.f-heat*float3(.07,.108,.153);
            if(family==1) {
                metal=max(.925f,metal);
                rough=clamp(rough*.81f+.061f*band+.101f*patch+.064f*runs*resolved+
                            .069f*heat+.044f*micro*brush,.154f,.4f);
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
                paint=mix(paint*float3(1.63,1.50,1.29),sqrt(paint)*.38f,pale);
                float2 hex=abs(v.tile.xy);
                float wall=max(hex.x,dot(hex,float2(.5f,.8660254f)))/.8660254f;
                bevel=sm(.70,.98,wall)*sm(.133,.025,pixel);
                paint*=(1.f+.36f*soot+.44f*v.tile.z)*(1.f-.34f*bevel);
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
        float4 t=land.sample(terrain,v.albedo.xy);
        paint=toLinear(t.rgb);rough=t.a;
    }
    float3 h=normalize(view+keyDir),r=reflect(-view,n);
    float nv=saturate(dot(view,n)),nl=saturate(dot(n,keyDir)),nh=saturate(dot(n,h));
    float visibilitySun=visibility(map,v.pos,outward,c.focus.xyz);
    float3 f0=mix(float3(.04),paint,metal);
    float3 F=mix(f0,float3(1),powr(1-saturate(dot(view,h)),5.f));
    float a2=sq(sq(rough)), k=sq(1+rough)*.125f;
    float D=a2/max(.000001f,PI16*sq(nh*nh*(a2-1)+1));
    if(broad>1.f){
        float3 tangent=normalize(cross(axis,n));
        float tx=dot(tangent,h)*broad;
        float ty=dot(cross(n,tangent),h)/broad;
        D=a2/(M_PI_F*sq(tx*tx+ty*ty+nh*nh*a2));
    }
    float vis=.25f/((nv*(1-k)+k)*(nl*(1-k)+k));
    float3 lit=(paint*(1-metal)/PI16+F*D*vis)*nl*float3(3.82,3.01,2.18)*visibilitySun;
    float3 sky;
    if(kind<=2 || kind>=6){
        constexpr sampler dome(coord::normalized,s_address::repeat,t_address::clamp_to_edge,filter::linear,mip_filter::linear);
        float2 uv=float2(atan2(r.y,r.x)/(2*M_PI_F),asin(clamp(r.z,-1.f,1.f))/M_PI_F)+.5f;
        float lod=clamp(log2(83.f*rough*rough),.82f,6.2f);
        sky=float3(env.sample(dome,uv,level(lod)).xyz);
        // The same sky and coastline are seen by the lens through a long
        // atmospheric path. Tint less in reflection, preserving the strong
        // contrast of lit cloud against deep sky and the sea below it.
        float neutral=dot(sky,float3(.22,.68,.10));
        sky=mix(sky,float3(neutral),.21f)*1.24f;
        sky+=float3(.093,.09,.083)*(.94f+.25f*r.z);
        sky+=float3(.79,.61,.398)*powr(saturate(dot(r,keyDir)),18.f)*visibilitySun;
        sky*=.76f+.24f*visibilitySun;
    } else {
        sky=mix(float3(.118,.093,.077),float3(.095,.195,.385),sm(-.18,.22,r.z));
        sky+=float3(.84,.68,.49)*bell((r.z-.045)*(6.9f-rough*4));
        sky+=float3(1.42,.97,.52)*powr(saturate(dot(r,keyDir)),9.f);
        sky*=.71f+.29f*visibilitySun;
    }
    float3 ambient=paint*(1-metal)*(.735f+n.z*.265f)*float3(.245,.302,.395)*(.39f+.61f*ao);
    float3 specular=sky*mix(f0,max(f0,float3(sq(1-rough))),powr(1-nv,5.f))*(1-.29f*rough);
    if(family==4 || family==5)specular*=family==4?.69f:.21f;
    float3 color=lit+ambient+specular*(.25f+.75f*ao);
    if(kind==5)color*=.70f;
    if(kind>=6 && v.local.z<1.05f && length(v.local.xy)>1.6f)color*=.53f+.41f*sm(.14,.85,nl);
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
        if(family==4) {
            // Sky ambience picked up by the ceramic facets, with a warm
            // ground return and a narrow, abraded bevel at grazing angles.
            float3 fill=mix(float3(.32,.285,.23),float3(.44,.56,.8),sm(-.96,.9,r.z));
            color+=paint*fill*(.62f+.38f*ao);
            color+=float3(.014,.018,.026)*bevel*(.54f+.46f*nl);
        }
        if(family==4 || family==5 || family==6){
            float pad=sm(250,110,v.pos.z)*sm(175,35,range);
            float edge=powr(1.f-nv,3.8f)*sm(-.26,.48,dot(view,-keyDir));
            color+=float3(.021,.022,.024)*pad*(.22f+.78f*nv)*ao;
            color+=float3(.142,.162,.212)*edge*ao;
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
