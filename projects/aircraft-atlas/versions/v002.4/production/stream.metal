// Each port draws an instanced set of 3-D streamlines. Tangents are projected
// before extrusion so the moving filaments stay legible in wide-angle views.
// The field stores premultiplied colour separately from the sharp captions.
struct Port {float4 center,axis,right,style;};
struct TrailVarying {
 float4 pos [[position]];
 float4 coords;
 float4 pass [[flat]];
 float4 tone [[flat]];
};
float3 track(constant Port& e,uint k,float t,float time){
 float3 d=e.axis.xyz, r=e.right.xyz, up=cross(d,r);
 float kind=e.right.w,R=e.center.w;
 float f=float(k),seed=fract(f*.618034+e.style.w);
 float fraction=mix(.29,.992,sqrt(fract(f*.354773+.138)));
 if(kind==2.)fraction=.78+.214*seed;
 if(kind==3.)fraction=.5+.49*seed;
 if(kind<0.)fraction=.32+.65*sqrt(seed);
 if(k==0)fraction=0.;
 float a=f*2.399963+e.style.w*4.7;
 if(k==1||k==2){
   a=k==1?1.245:4.7;
   fraction=kind==2.?.91:.595;
 }
 float fly=kind<0.?-1.:1.;
 float v=fly*t-time*e.style.y;
 float twist=kind==3.?1.03:kind<0.?-.26:.21;
 float compression=kind<0.?1.+.78*smoothstep(.08,.97,t):
     (kind==3.?1.-.23*smoothstep(.0,.6,t)+.125*t*t:1.+(kind==2.?.14:.59)*t*t);
 float flutter=(kind<0.?.021:kind==3.?.044:.085)*smoothstep(.03,.93,t);
 a+=t*twist+flutter*.56*sin(v*6.+f);
 float3 p=e.center.xyz+d*(t*e.axis.w);
 float2 ring=float2(cos(a),sin(a));
 if(kind==4.)ring=sign(ring)*pow(abs(ring),float2(.46,.46))*float2(.93,.83);
 float2 off=ring*compression*fraction;
 if(k!=0)off+=flutter*(float2(sin(v*9.+f*.71),cos(v*6.1+f*1.71))+.37*float2(cos(v*22.-f),sin(v*17.-f)));
 return p+R*(r*off.x+up*off.y);
}
vertex TrailVarying trailVert(uint i [[vertex_id]],uint n [[instance_id]],constant Lens& c [[buffer(0)]],
 constant Port* streams [[buffer(1)]]){
 uint k=n%32;
 constant Port& e=streams[n/32];
 float t=float(i>>1)/96.,side=i%2==1?1.:-1.,time=c.timing.x;
 float f=float(k),kind=e.right.w;
 float4 q=c.stable*float4(track(e,k,t,time),1.);
 float4 z=c.stable*float4(track(e,k,t+.002,time),1.);
 if(k==0||k>=24)z=q+c.stable*float4(e.axis.xyz*.02,0.);
 float2 deriv=(z.xy/max(z.w,.01)-q.xy/max(q.w,.01))*c.jit.zw*250.;
 float2 tangent=deriv/max(.00001,length(deriv));
 float2 normal=float2(-tangent.y,tangent.x);
 // Use layout points for the width and arrow profile. Convert only the
 // final displacement to physical output pixels so the jet stays legible.
 float pixelsPerPoint=c.jit.z/1280.f;
 float radius=e.center.w*c.proj[0][0]*.5*1280.f/max(.1,q.w);
 float screenR=clamp(radius,1.,420.);
 float stroke=e.style.z*clamp(.56+.013*screenR,.78,1.92);
 float airy=kind==3.?.66:kind<0.?.71:1.;
 float halfW=k==0?screenR*(kind<0.?1.1+t:kind==3.?1.:1.14+t*.65):
             k>=24?(screenR*mix(.2,.54,t)+.5):(k<3?12.2:5.4)*stroke;
 q.xy+=normal*halfW*pixelsPerPoint*(2.*side/c.jit.zw)*q.w;
 float strength=e.style.x;
 // The pylon occupies the top of the bypass annulus.
 if(kind==2.&&k!=0){
    float a=k==1?1.245:k==2?4.7:f*2.399963+e.style.w*4.7;
    strength*=smoothstep(-.73,-.23,sin(a+.10));
 }
 // At nearly axial incidence projected broad ribbons fold over themselves.
 // Reduce their width and energy as the longitudinal projection disappears.
 float angular=length(cross(e.axis.xyz,c.forward.xyz));
 if(k>=24||k==0)strength*=smoothstep(.4,.84,angular);
 strength*=smoothstep(.065,.245,angular);
 float seed=fract(f*.618034+e.style.w);
 return {q,float4(t,side,halfW,max(1.,length(deriv)/pixelsPerPoint)),
     float4(f,kind,seed,strength),float4(e.style.y,time,airy,e.style.z)};
}
fragment half4 trailFrag(TrailVarying a [[stage_in]],
 texture2d<half,access::read> guide [[texture(0)]],texture2d<half,access::read> cover [[texture(1)]]){
 uint2 pixel=uint2(a.pos.xy);
 float depth=1./a.pos.w;
 float coverage=float(cover.read(pixel).a);
 float z=float(guide.read(pixel).w)/max(.001,coverage);
 float occ=(coverage>.01&&depth>z+.007)?1.-coverage:1.;
 float k=a.pass.x,kind=a.pass.y,seed=a.pass.z;
 float t=a.coords.x,w=a.coords.z,q=abs(a.coords.y);
 float visibility=(1.-smoothstep(.58,1.,t))*smoothstep(.0,.045,t);
 if(kind<0.)visibility=(1.-smoothstep(.47,1.,t))*smoothstep(0.,.085,t);
 float time=a.tone.y,rate=a.tone.x;
 float signedT=kind<0.?-t:t;
 float phase=signedT*(kind==3.?1.32:1.04)-time*rate*(.83+seed*.35)+seed;
 float behind=fract(-phase);
 float transit=smoothstep(.0,.042,behind)*(1.-smoothstep(.045,.52,behind));
 float gain=visibility*a.pass.w*occ;
 float3 hue=kind<0.?float3(.0,.74,.95):kind==3.||kind==5.?float3(.0,.68,.95):kind==2.?float3(.04,.60,1.):float3(.08,.39,1.);
 float3 beam=kind<0.?float3(.64,1.,1.):kind==1.||kind==4.?float3(.60,.91,1.):float3(.68,1.,1.);
 float3 ink=kind<0.||kind==5.?float3(0.,.30,.54):float3(.025,.18,.51);
 float3 color;float alpha;
 if(k==0.||k>=24.){
  float width=k==0.?2.34:4.5;
  float texture=.70+.16*sin(phase*6.28+k*.148)+.12*fb(float2(signedT*10.-time*rate*8.,a.coords.y*9.+k*6.));
  alpha=exp(-q*q*width)*texture*(k==0.?.43:.103)*gain*a.tone.z;
  color=mix(hue,beam,.19+.33*transit);
 }else{
  bool hero=k<3.;
  float width=(hero?1.20:.56)*a.tone.w*(.86+.32*seed);
  float x=w*q;
  float d=behind*a.coords.w/max(.91,a.tone.w);
  float boost=hero?smoothstep(0.,2.,d)*(1.-smoothstep(13.+q*5.,14.+q*5.,d)):0.;
  float arrow=boost*min(.515*d,9.75)*a.tone.w;
  float widthNow=width*(.59+.69*transit)+arrow;
  float core=1.-smoothstep(widthNow-.47,widthNow+.49,x);
  float band=1.-smoothstep(widthNow+.2,widthNow+1.57,x);
  float glow=exp(-q*q*6.);
  float moving=max(boost,.36+.64*transit);
  if(!hero)moving=.09+.75*transit;
  float aLine=band*mix(.44,1.,moving)+glow*.2;
  color=mix(ink,hue,saturate(glow*.6+.1));
  color=mix(color,beam,core*(.72+.28*max(boost,transit)));
  alpha=clamp(aLine,0.,1.)*gain*(hero?.65+.35*moving:.56*moving+.055);
 }
 return half4(half3(color*alpha),half(alpha));
}
