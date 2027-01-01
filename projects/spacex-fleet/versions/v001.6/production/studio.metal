#include <metal_stdlib>
using namespace metal;
struct Lens{
 float4 eye,ax,ay,az; // eye.w = vertical span, ax.w = distance / span, ay.w & az.w = lens shift
 float4 info,fx,misc,design,ink,stage,boxA,boxB,punch;  // seconds, sweep, lighting mode, strength; deck, dust, pulse, fade; focus, aperture, subpixel
};
struct V{float4 p,n,col;};
struct Surf{float4 clip [[position]];float3 P,N;float4 col;float metal;float3 object;float z;};
struct Quad{float4 clip [[position]];float2 uv;};
struct Jet{float4 base,tip;float4 a;};
struct Fire{float4 clip [[position]];float2 uv;float4 a;float radius;};
float hash(float2 p){
 float3 p3=fract(p.xyx*float3(.1031,.1030,.0973));p3+=dot(p3,p3.yzx+33.33);return fract((p3.x+p3.y)*p3.z);
}
float noise(float2 p){
 float2 i=floor(p),f=fract(p);f=f*f*(3.-2.*f);
 return mix(mix(hash(i),hash(i+float2(1,0)),f.x),mix(hash(i+float2(0,1)),hash(i+1),f.x),f.y);
}
float fb(float2 p){
 float n=0.,amp=.55;
 for(int j=0;j<5;j++){n+=amp*noise(p);p=float2(1.62*p.x-1.3*p.y,1.3*p.x+1.62*p.y)+17.71;amp*=.49;}
 return n;
}
float sq(float f){return f*f;}
float bell(float x,float w){return exp(-sq(x/w));}
float3 sat(float3 c,float s){return mix(dot(c,float3(.25,.64,.11)),c,s);}
float4 project(float3 p,constant Lens& l){
 float3 d=(p-l.eye.xyz)/l.eye.w;
 float z=dot(l.az.xyz,d);float2 xy=float2(dot(l.ax.xyz,d)*.5625,dot(l.ay.xyz,d))*l.ax.w*2.;
 return float4(xy+(float2(l.ay.w,l.az.w)+l.misc.zw)*z,.005,z);
}
float3 sunPos(float3 p,constant Lens& l){
 float3 key=normalize(-.72*l.ax.xyz+(.88+.27*sin(l.info.y))*l.ay.xyz-.5*l.az.xyz);
 float3 right=normalize(cross(l.ay.xyz,key)),up=cross(key,right);
 float3 delta=(p-l.eye.xyz)/l.eye.w-l.ax.w*l.az.xyz;
 return float3(dot(right,delta)*.82,dot(up,delta)*.82,.5+dot(key,delta)*.066);
}
struct Motion {float4 spread,axis;};
struct Point {float3 p,n;};
float2 rot(float2 p,float a){float sn=sin(a),cs=cos(a);return float2(cs*p.x-sn*p.y,sn*p.x+cs*p.y);}
Point displaced(V a,uint i,device const float4 *piece,constant Motion& m) {
 float3 p=a.p.xyz,n=a.n.xyz;
 if(m.spread.x>0.){
  float4 local=piece[i];
  float3 c=local.xyz;
  float seed=local.w;
  float3 rand=fract(float3(seed*17.3,seed*61.13,seed*113.07))*2.-1.;
  float dist=m.axis.z;
  float alpha=smoothstep(dist*seed,1.+dist*seed,m.spread.x*(1.+dist));
  float3 d=c-float3(0.,m.axis.y,0.);
  float3 travel=d*float3(m.spread.z,m.spread.y,m.spread.z);
  if(m.axis.w==1.){
   // Group the fittings along the engine's local shaft, with radial clearance.
   travel.y+=m.spread.y*.13*rand.x;
   travel.xz+=normalize(c.xz+.00001)*m.spread.z*.16;
  }else if(m.axis.w==9.){
   // Keep axisymmetric bells, seals and combustion chambers co-axial.
   float side=smoothstep(.043,.29,length(c.xz));
   travel.xz+=m.spread.z*.14*side*normalize(c.xz+1.e-5);
   rand*=float3(side,.26+.74*side,side);
  }else if(m.axis.w==6.){
   // Ceramic shingles. Give each course a neighbour, with a narrow ridge
   // raised towards the lens. Vary the lift less than the thickness of a tile.
   float theta=atan2(c.x,c.z+1.);
   float front=theta+.093*c.y+.11*sin(c.y*1.8);
   float wave=smoothstep(-.66,-.02,front)*(1.-smoothstep(.23,1.18,front));
   float level=smoothstep(.06,.51,m.spread.x-.31*saturate(.42+.41*front)-.11*seed);
   alpha=level*wave;
   travel=normalize(float3(c.x,0.,c.z+1.))*m.spread.z*(.28+.83*wave+.48*seed);
  }else if(m.axis.w==7.){
   // The panel is made of narrow diodes, bus bars, and backing rails.
   // Translate entire rows together on the normal of the blanket.
   float wave=sin(c.x*2.4+1.31*c.y);
   float rank=saturate(.47+(c.x-9.5)*.135+c.y*.056);
   alpha=smoothstep(.013,.61,m.spread.x-.34*rank-.028*seed);
   float lift=smoothstep(-.93,.92,wave);
   float cell=1.-smoothstep(-.15701,-.15602,c.z);
   travel=float3(.003*rand.x,.006*rand.y,-m.spread.y*(cell*(.15+.81*lift+.093*seed)-.04*(1.-cell)));
   alpha*=.013+.987*cell;
  }else if(m.axis.w==8.){
   // Lift the nozzles on their own centre lines. The dense plumbing high
   // on the thrust frame has more radial clearance than the exit bells.
   float v=saturate((c.y+.19)*.43);
   alpha=smoothstep(.01,.93,m.spread.x*1.17-.12*seed);
   travel.y+=m.spread.y*v*.38*rand.z;
   travel.xz+=float2(rand.x,rand.y)*m.spread.z*.57*v;
  }else if(m.axis.w==2.){
   // Each thermal tile lifts on its local radial, in a travelling wave.
   float theta=atan2(c.x,c.z+1.);
   float row=.28*saturate(.46+c.y*.051)+.26*(.5+.5*sin(theta*1.6-.41));
   alpha=smoothstep(row+.024+seed*.104,row+.383+seed*.079,m.spread.x);
   travel=normalize(float3(c.x,0.,c.z+1.))*m.spread.z*(.31+1.11*seed);
  }else if(m.axis.w==3.){
   travel=m.spread.y*float3(.03*rand.x,.10*rand.y,rand.z*.81+.45);
  }else if(m.axis.w==5.){
   // The settling front travels from root to tip in panel coordinates.
   alpha=smoothstep(.04,.71,m.spread.x*1.18-.36*abs(c.x)/16.-.13*seed);
   travel=m.spread.y*float3(rand.x*.28,rand.y*.18,rand.z*.65+.39);
  }else if(m.axis.w==4.){
   alpha=smoothstep(.03,.93,m.spread.x*1.2-.25*seed);
   travel.y+=m.spread.y*.25*rand.z;
   travel.xz=rot(c.xz,rand.z*alpha*.37)*(1.+m.spread.z)-c.xz;
  }
  travel+=rand*m.spread.w;
  float3 q=p-c;
  float a1=m.axis.x*alpha*rand.y;
  q.xz=rot(q.xz,a1);n.xz=rot(n.xz,a1);
  float a2=m.axis.x*alpha*rand.x*.6;
  q.yz=rot(q.yz,a2);n.yz=rot(n.yz,a2);
  p=c+q+travel*alpha;
 }
 return {p,n};
}
float drafted(float2 uv,constant Lens& l){
 if(l.ink.x<.001)return 0.;
 return l.ink.x*(1.-smoothstep(-.003,.003,uv.x+(uv.y-.5)*l.ink.z-l.ink.y));
}
vertex float4 shadowVertex(uint i [[vertex_id]],device const V *v [[buffer(0)]],constant Lens& l [[buffer(1)]],device const float4x4 *poses [[buffer(2)]],device const float4 *piece [[buffer(3)]],constant Motion& mtn [[buffer(4)]]){
 float4 a=v[i].p;float3 p=(poses[int(a.w+.5)]*float4(displaced(v[i],i,piece,mtn).p,1)).xyz;
 return float4(sunPos(p,l),1);
}
float shade(float3 p,constant Lens& l,depth2d<float> depth,float nl){
 float3 proj=sunPos(p,l);
 float2 uv=proj.xy*float2(.5,-.5)+.5;
 if(any(abs(proj.xy)>.995))return 1.;
 constexpr sampler pcf(coord::normalized,address::clamp_to_edge,filter::linear,compare_func::greater_equal);
 float total=0.;
 float z=proj.z+.000053+.000126*(1.-nl);
 for(int x=-1;x<=1;x++)for(int y=-1;y<=1;y++)
  total+=depth.sample_compare(pcf,uv+float2(x,y)*.000647,z);
 return total/9.;
}
vertex Surf geometry(uint i [[vertex_id]],device const V *v [[buffer(0)]],constant Lens& l [[buffer(1)]],device const float4x4 *poses [[buffer(2)]],device const float4 *piece [[buffer(3)]],constant Motion& mtn [[buffer(4)]]){
 V a=v[i];Point g=displaced(a,i,piece,mtn);float4x4 m=poses[int(a.p.w+.5)];float3 p=(m*float4(g.p,1)).xyz;
 float3 n=normalize((m*float4(g.n,0)).xyz);
 float4 c=project(p,l);
 return {c,p,n,a.col,a.n.w,a.p.xyz,c.w};
}
vertex Quad wireVertex(uint i [[vertex_id]],device const V *v [[buffer(0)]],constant Lens& l [[buffer(1)]],device const float4x4 *poses [[buffer(2)]],device const float4 *piece [[buffer(3)]],constant Motion& mtn [[buffer(4)]]){
 float4 a=v[i].p;float3 p=(poses[int(a.w+.5)]*float4(displaced(v[i],i,piece,mtn).p,1)).xyz;
 float4 clip=project(p,l);
 return {clip,float2(a.w,clip.w)};
}
fragment half4 wireInk(Quad q [[stage_in]],constant Lens& l [[buffer(1)]]){
 float2 uv=q.clip.xy/float2(1280,720);
 float mask=drafted(uv,l);
 float r=bell(uv.x-l.stage.x-.25*(uv.y-.5),.053);
 float3 tint=mix(float3(.86,.92,1.),float3(2.4,.12,.035),r);
 float v=mask*l.ink.w*clamp(1.-(q.uv.y-l.ax.w)*.64,.42,1.6);
 return half4(half3(tint*v),0);
}
float strip(float3 r,float3 axis,float wid,float3 along,float len,float soft){
 float x=abs(dot(r,axis)), y=abs(dot(r,along));
 return (1.-smoothstep(wid,wid+soft,x))*(1.-smoothstep(len,len+soft,y));
}
fragment half4 material(Surf s [[stage_in]],constant Lens& l [[buffer(1)]],depth2d<float> depth [[texture(0)]]){
 float3 N=normalize(s.N),view=normalize(l.eye.xyz-s.P);
 if(dot(view,N)<0)N=-N;
 float3 p=s.object;
 float a=atan2(p.z,p.x);
 float3 base=max(.004,s.col.rgb);
 float metal=s.metal;int tag=int(s.col.w*.5);
 float rough=clamp(s.col.w-2*tag,.065,.94);
 float t=l.info.x,sw=l.info.y,style=l.info.z;
 float2 uv=float2(a*4,p.y);
 float scale=clamp(1.-l.eye.w/38.,0.,1.);
 if(tag==2){
  float grain=noise(uv*float2(9,600));
  float rolls=noise(uv*float2(.3,7));
  rough=clamp(rough*.76+(grain-.5)*.09*scale+(rolls-.5)*.055,.09,.65);
  N=normalize(N+float3(0,(grain-.5)*.009*scale+(rolls-.5)*.006,0));
  base*=.92+.08*grain;
 }else if(tag==1){
  float fleck=noise(uv*500);
  base=max(float3(.012),base)*(.8+.35*fleck);
  rough=.68;
  if(l.stage.w==142.){
    base+=float3(.037,.042,.049)*(.73+.43*noise(p.xy*48.));
    rough=.53;
  }
 }else if(tag==3){
  base+=float3(.0035)*(sin(uv.x*1700)*sin(uv.y*1450)+1.)*scale;
 }else if(tag==4){rough=.095;metal=.68;}
 float3 R=reflect(-view,N);
 float3 back=-l.az.xyz,right=l.ax.xyz,up=l.ay.xyz;
 float3 r=float3(dot(R,right),dot(R,up),dot(R,back));
 float theta=sw*.94 + .08*(p.y/max(1.,l.eye.w));
 float3 rx=float3(cos(theta),0,sin(theta));
 float3 ry=float3(0,1,0);
 float3 rz=cross(rx,ry);
 float softness=.007+rough*rough*.7;
 float q=strip(r,rx,.025,ry,.85,softness);
 float q2=strip(r,rz,.12,ry,.95,softness);
 float q3=strip(r,ry,.035,rx,.76,softness)*smoothstep(-.8,.2,r.z);
 float softbox=bell(dot(r,rx)+.49,.26+rough*.54)*smoothstep(-.7,.6,r.y);
 float3 env=(.023+.12*max(r.y,0.)+.065*max(-r.y,0.))*float3(.83,.91,1.);
 env+=float3(.83,.9,1.0)*q*5.+float3(1.,.97,.94)*(q2*1.9+q3*3.+softbox*2.6);
 env+=float3(1.,.15,.046)*bell(dot(r,rx)-.55,.014+softness)*max(0.,-r.z)*1.9;
 // Pairs of practicals along each side of the travelling camera.
 float w=dot(r,rx),k=dot(r,rz);
 float bank=bell(abs(w)-.375,.009+.57*softness)+.42*bell(abs(w)-.399,.007+.39*softness);
 float bar=bell(r.y+.36,.019+softness)*smoothstep(.18,.55,abs(k));
 env+=float3(.87,.93,1.)*(bank*3.92+bar*1.91)*(.13+.87*abs(k));
 env+=float3(.65,.72,.81)*(.051+.14*smoothstep(.39,.95,-r.y));
 float3 key=normalize(-.72*right+(.88+.27*sin(sw))*up+.5*back);
 float3 rim=normalize(.8*right+up-.82*back);
 float3 h=normalize(key+view);
 float nv=saturate(dot(view,N)),nl=saturate(dot(N,key)),nr=saturate(dot(N,rim));
 float fres=pow(1.-nv,4.);
 float3 F0=mix(float3(.043),base,metal);
 float3 F=mix(F0,float3(.91-rough*.44),fres);
 float3 fill=float3(.85,.91,1.0);
 float lit=shade(s.P,l,depth,nl);
 float3 diff=.084*fill+1.04*nl*lit+fill*.46*nr+.12*max(0.,dot(N,-right-up*.42));
 float3 spec=env*(1.02-rough*.89)*F*(.25+.75*lit);
 spec+=F0*pow(saturate(dot(h,N)),mix(145.,6.,rough))*1.34*lit;
 spec+=float3(.9,.94,1.)*pow(1.-nv,3.)*(.092+nr*1.69+.24*nl);
 spec+=float3(.91,.95,1.)*(.031+.112*nr+.096*lit)*pow(saturate(dot(N,normalize(-back+.78*right+.32*up))),3.);
 float3 col=base*diff*(1.-metal*.90)+spec;
 col*=.62+.25*lit;
 if(style==1.||style==5.)col=(col+.039*base+.013*F)*.65;
 if(tag==6){
  // Spun metal, cooling bands and fine annular machining traces.
  float lathe=sin(p.y*452.3)*.091+sin(p.y*172.42)*.069;
  float rings=pow(.5+.5*cos(p.y*31.19),12.);
  float bounce=bell(abs(dot(N,view))-.128,.05);
  col*=.36+.61*max(0.,-N.y);
  col*=1.+lathe*scale+.25*rings;
  col+=float3(.094,.09,.086)*(bounce*.34+rings*.24)*scale;
 }
 if(style==2.||style==4.){
   col*=float3(.77,.88,1.08);
   col+=float3(1,.6,.28)*pow(saturate(dot(N,normalize(-right*.7-up*.9-back*.28))),2.)*.27;
 }
 if(l.design.w>.5){
  float cells=smoothstep(1.45,2.28,abs(p.x));
  col+=cells*float3(.018,.043,.092)*(.65+.35*noise(p.xy*4.));
  if(l.punch.w>1.){
   float f=clamp((l.stage.x+.12)*.8,0.,1.);
   float sheen=bell((p.x-9.8)-5.23*(f-.35)+p.y*.35,.46);
   col+=cells*float3(.095,.186,.39)*sheen;
   if(base.z>base.x*4.){
    col*=float3(.38,.59,1.21);
    col+=float3(.009,.021,.057)*smoothstep(.954,.983,abs(sin(p.x*293.)));
   }
  }else col+=cells*float3(.16,.24,.34)*bell(p.x/l.eye.w+.42*sin(t*4.2),.09);
 }
 if(l.punch.w>1. && style==0.){
  // Narrow edge glints and a broad neutral key travel at dolly speed.
  float sweep=.02+.46*l.stage.y;
  float3 stripLight=normalize(-right*(1.-sweep)+up*.52-back*.83);
  float caustic=pow(saturate(dot(R,stripLight)),18.);
  col+=float3(.49,.71,.94)*caustic*(.02+.48*metal+.31*fres)*(.246+.754*lit);
  col+=float3(.90,.66,.45)*pow(saturate(dot(R,normalize(right*.81+up*.24+back*sweep))),45.)*.138;
  col+=float3(.041,.05,.063)*nr*(.32+.68*metal);
  if(l.stage.w==154.){
   float power=s.P.x<-1.14?l.punch.x:s.P.x>1.14?l.stage.z:l.punch.y;
   float edge=max(.0,dot(normalize(-right+up*.19-back*.20),N));
   col+=float3(.39,.52,.76)*power*(.018+.24*edge*edge+.37*fres);
   col+=float3(.82,.70,.49)*power*pow(saturate(dot(R,normalize(-right+.17*up+.22*back))),16.)*.51;
  }
  if(l.stage.w==142.){
   float ridge=bell(p.x+p.y*.37-1.12-1.83*l.stage.y,.77);
   col+=float3(.11,.128,.148)*(.38+1.6*ridge)*nr*lit;
   col+=float3(.234,.155,.089)*pow(1.-nv,2.)*(.36+.79*nl);
  }
  if(l.stage.w==73.){
   float warmth=s.P.x<-2.1?l.punch.x:s.P.x>2.1?l.stage.z:l.punch.y;
   col+=warmth*float3(.92,.143,.014)*max(.08,-N.y)*exp(-abs(s.P.y)*2.07);
  }
 }
 float hot=l.info.w;
 if(style==4.){
  float flow=fb(float2(p.y*.65+t*28,a*3.7));
  float shield=smoothstep(.21,.79,-dot(N,up))+.72*fres;
  float thermal=hot*(.48+.99*flow)*(.28+.65*smoothstep(13.,51.,p.y));
  col+=thermal*float3(1.76,.23,.021)*shield;
 }else if(hot>0.){
  float v=max(0.,p.y);
  col+=float3(1,.285,.06)*(max(0.,-N.y)*.8+.10+fres*.42)*hot*exp(-v/3.2);
 }
 col*=.94+.065*sin(sw*1.4+p.y*.32);
 float2 st=s.clip.xy/float2(1280,720);
 float ink=drafted(st,l);
 float3 derivative=fwidth(N);
 float edge=clamp(length(derivative)*1.7,0.,1.);
 float wireMix=dot(col,float3(.25,.63,.12))*.014+edge*.209+(.0037+fres*.066);
 col=mix(col,float3(wireMix),ink);
 // Two opposing specular rails trace the full circumference of a nozzle.
 float rail=bell(length(r.xz)-.91,.014+rough*.09);
 if(tag==6) col+=float3(.42,.52,.68)*rail*(.07+.28*nl);
 return half4(half3(col),half(s.z));
}
vertex Quad skyVertex(uint i [[vertex_id]]){
 float2 v=float2((i<<1)&2,i&2);return {float4(v*2.-1.,0,1),float2(v.x,1.-v.y)};
}
// Layered atmospheric perspective. Different projected velocities at each
// depth keep the thin vehicle silhouette readable against the cloud banks.
float2 advection(float2 uv, float t){
 return float2(noise(uv*1.39+t*.08),noise(uv*1.91+float2(7.13,-t*.04)))-.5;
}
float cirrus(float2 p,float t){
 float2 uv=p+.31*advection(p,t);
 float w=fb(uv+.18*fb(3.1*uv));
 return .68*w+.22*fb(uv*5.1+w)+.10*fb(uv*16.+.81*w);
}
float3 skyway(float2 p,constant Lens& l){
 float t=l.info.x,drift=l.stage.y,id=l.stage.w;
 bool dusk=l.info.z==6.;
 bool rise=id==182.||id==178.;
 bool deck=id==59.||id==88.||id==137.||id==202.||id==227.;
 float u=clamp((l.stage.x+.12)*.8,0.,1.);
 float w=deck?.54:1.;
 float travel=(.46*u+.54*drift)*w;
 float2 tilt=rot(p,(.17-.36*drift)*w);
 float2 step=float2(-.23*drift-.18*u,(rise?-1.:1.)*travel*(dusk?.48:.77));
 float2 q=tilt*float2(1.,1.34)+float2(1.17*id,2.54)+step;
 float f=cirrus(q*2.9,t);
 float g=cirrus(q*float2(1.7,3.72)+step*.77+7.11,t);
 float b=smoothstep(.32,.77,p.y+.16*f+.17);
 float d=smoothstep(.384,.752,f-.080+.162*b);
 float3 midnight=mix(float3(.012,.026,.058),float3(.33,.125,.07),smoothstep(-.34,.57,p.y));
 float3 clear=mix(float3(.022,.059,.12),float3(.69,.73,.76),smoothstep(-.62,.46,p.y+.21*f));
 float3 bottom=mix(float3(.107,.153,.211),float3(1.42,1.413,1.35),d);
 float haze=.136+.49*bell(p.y-.17,.36);
 float3 sky=mix(clear,bottom,.64-.22*b);
 if(dusk)sky=mix(midnight,bottom*float3(.44,.21,.15),.43);
 float front=smoothstep(.428,.745,g+(p.y-.07)*.077);
 float light=fb(q*9.6-5.4+g);
 float shadow=smoothstep(.21,.7,.59*g+.41*light);
 float3 fog=mix(float3(.063,.087,.124),float3(1.34,1.21,1.09),.61*shadow+.39*d);
 if(dusk)fog*=float3(.63,.289,.142);
 sky=mix(sky,fog,front*.89);
 float2 source=p+float2(id==198.?-.79:.63-.17*drift,.26);
 float shafts=noise(float2(atan2(source.y,source.x)*33.,t*.04));
 float halo=bell(length(source),.29);
 sky+=float3(1.,.614,.292)*(.065+.132*shafts)*halo*(.78+.42*(1.-front));
 sky+=float3(1.,.96,.76)*3.34*bell(length(source),.064)*(1.-front)*(dusk?.68:.17);
 if(!dusk)sky+=haze*float3(.109,.131,.179);
 float gain=dusk?.82:mix(.29,.77,smoothstep(-.56,.49,p.y));
 if(id==182.||id==218.||id==194.)gain*=.31;
 if(id==82.||id==54.||id==86.)gain*=.34;
 return sky*gain;
}

fragment half4 sky(Quad q [[stage_in]],constant Lens& l [[buffer(1)]]){
 float2 uv=q.uv, p=(uv-.5)*float2(1.77778,1);
 float t=l.info.x,sw=l.info.y,style=l.info.z;float3 c;
 float vign=exp(-dot(p,p)*1.18);
 if(style==1.||style==5.){
   c=float3(.96,.968,.98)*(.87+.48*vign+.23*exp(-sq((p.y-.24)/.12)));
   if(style==5.)c*=1.-.055*smoothstep(.482,.50,abs(fract((p.x+sw*.06)*3.5)-.5));
 }else if(style==2.||style==4.){
   float drift=l.stage.y;
   float u=clamp((l.stage.x+.12)*.8,0.,1.);
   float2 space=rot(p,-.179+.39*drift);
   float horizon=space.y-.062-sq(space.x+.03)*.34+.094*sin(sw*.61)+.132*space.x+.077*(u-.5);
   float2 stars=space*362+float2(sw*11.,t*.94);
   float star=hash(floor(stars));
   c=float3(.0013,.0023,.006)+float3(.007,.012,.022)*vign;
   if(star>.994)c+=float3(.65,.79,.98)*bell(length(fract(stars)-.5),.135)*pow(star,200.);
   float3 glow=mix(float3(.098,.29,.58),float3(1.,.43,.12),bell(p.x+.48,.22));
   c+=glow*(.29*exp(-abs(horizon)*14.)+1.25*bell(horizon,.013)+2.1*bell(horizon,.002));
   if(horizon>0.){
    float2 field=float2(space.x+.017*t-.23*drift,sqrt(horizon+.005)*1.7-.19*u);
    float2 wind=float2(fb(field*2.3),fb(field*3.3-73.));
    field+=.26*(wind-.5);
    float density=.68*fb(field*7.)+.23*fb(field*31.)+.09*fb(field*180.);
    float clouds=smoothstep(.28,.8,density+.25*(fb(field*81.)-.5));
    float3 ground=mix(float3(.018,.059,.103),float3(.57,.67,.74),clouds);
    ground*=.67+1.16*smoothstep(.29,.74,fb(field*87.3+wind*.35));
    ground+=float3(.09,.21,.32)*exp(-horizon*13.);
    c+=ground*(.31+.59*bell(space.x+.51,.46))*exp(-horizon*1.28);
   }
   if(style==4.)c+=float3(1,.34,.055)*.55*bell(horizon,.09);
 }else if(style==3.||style==6.){
   c=skyway(p,l);
   if(l.stage.w==176.){
    float2 ray=rot(p,l.stage.y*.66)*2.3+float2(l.info.y*.16,.16);
    float wave=fb(ray*5.7);
    float2 lines=abs(fract(ray*4.)-.5);
    c=float3(.082,.078,.068)*(.32+.76*wave+.23*noise(ray*239.));
    c*=1.-.61*smoothstep(.457,.488,max(lines.x,lines.y));
    c+=float3(.23,.17,.12)*bell(ray.x+.2,.011);
    c+=float3(.23,.17,.14)*bell(ray.x+.24,.011);
   }
 }else{
   float v=bell(p.y-.12,.30)*bell(p.x+.04,.69);
   c=float3(.002,.0026,.004)+float3(.021,.025,.03)*v+.042*bell(length(p-float2(.5*sin(sw),.05)),.38);
   c+=float3(.017,.02,.024)*bell(p.y-.29,.04)*vign;
   if(l.stage.w==8.||l.stage.w==62.||l.stage.w==154.||l.stage.w==227.){
    float x=p.x+.085*sin(sw*1.22);
    float group=abs(fract(x*2.7)-.5);
    float fall=bell(p.y+.18,.63)*smoothstep(-.67,.11,p.x);
    c+=float3(.69,.78,.9)*(.053*bell(group,.28)+.075*bell(group,.035)+.57*bell(group,.009))*fall;
    c+=float3(.57,.71,.88)*bell(p.y-.39,.017)*fall*.48;
   }
 }
 if(l.punch.w>1. && style==0.){
   float cool=bell(length(p-float2(.44-.12*l.stage.y,-.19)),.34);
   float warm=bell(length(p-float2(-.54,.36)),.38);
   c=c*.54+float3(.029,.039,.063)*cool+float3(.032,.017,.007)*warm;
   c+=float3(.011,.014,.02)*bell(p.y-.047-.08*p.x,.54)*bell(p.x-.26,.32);
 }
 float ground=l.fx.x;
 if(l.stage.w==888.||l.stage.w==59.||l.stage.w==88.||l.stage.w==137.){
  // Ray intersection with the landing surface in local metres.
  float2 frag=p-float2(.88889*l.ay.w,-.5*l.az.w);
  float3 dir=l.az.xyz*l.ax.w+frag.x*l.ax.xyz-frag.y*l.ay.xyz;
  bool detail=l.stage.w==888.,sn=l.stage.w==137.,twin=l.stage.w==88.;
  if(dir.y<0.&&l.eye.y>0.){
   float distance=-l.eye.y/dir.y;
   float3 g=l.eye.xyz+dir*distance;
   float2 at=g.xz;
   if(twin)at.x=abs(at.x)-16.;
   float2 joints=abs(fract(g.xz*.25)-.5);
   float seam=smoothstep(.477,.495,max(joints.x,joints.y));
   float concrete=fb(.96*g.xz)+.31*noise(g.xz*14.);
   float mat=.098+.12*concrete-.033*seam;
   float3 asphalt=mat*float3(.87,.93,.99);
   float d=length(at);
   asphalt*=1.-.69*bell(d,5.18);
   asphalt+=float3(.29,.25,.22)*bell(d-9.7,.116);
   asphalt+=float3(.28,.224,.136)*bell(d-10.52,.088);
   asphalt+=float3(.17,.174,.18)*bell(d-3.8,.129);
   float foot=length(abs(at)-(detail||twin?5.39:5.52));
   if(!sn)asphalt*=1.-.87*bell(foot,.59);
   asphalt*=1.-.68*bell(at.x+.5*at.y,2.03)*smoothstep(-1.,5.,at.y);
   asphalt+=float3(1.21,.45,.11)*bell(d,4.21)*l.info.w;
   float h=distance*l.ax.w/l.eye.w;
   float a=1.-smoothstep(l.ax.w+1.,l.ax.w+(detail?5.47:2.92),h);
   c=mix(c,asphalt,a);
  }
  ground=2.;
 }
 if(ground<.95){
  float d=p.y-ground;
  float grid=abs(fract(p.x/(d+.05)*.81)-.5);
  float3 plane=style==3.||style==6.?float3(.094,.103,.108):style==1.||style==5.?float3(.71,.72,.73):float3(.029,.033,.041);
  plane*=.7+.33*vign+.19*bell(p.x,.33)-.095*bell(grid,.004)+.066*noise(p*float2(60.,650.));
  plane*=1.-.71*bell(p.y-ground-.023,.028)*bell(p.x,.44);
  float offset=l.ay.w*.88889;
  float dx=p.x-offset;
  bool twin=t>43.5&&t<48.78;
  if(twin)dx=abs(dx)-16./l.eye.w;
  plane+=float3(1,.34,.047)*bell(dx,.086)*l.info.w*.71*(t>72.4&&t<74.5?smoothstep(73.48,74.2,t):1.);
  plane*=1.-.6*bell(dx,.15)*bell(d-.013,.017);
  if(style==3.&&d>0.){
   float2 runway=float2(p.x,.072)/(d+.021);
   float2 joints=abs(fract(runway*float2(.22,.46))-.5);
   float seam=smoothstep(.471,.5,max(joints.x,joints.y));
   float aggregate=noise(runway*19.7)*.62+.38*noise(runway*41.8);
   plane*=.66+.57*aggregate-.33*seam;
   float rim=abs(length(float2(dx,d*5.3-.083))-.29);
   plane+=float3(.24,.25,.24)*bell(rim,.009)*smoothstep(.019,.064,d);
   plane+=float3(.54,.46,.35)*bell(dx,.067)*bell(d,.19)*l.info.w;
  }
  c=mix(c,plane,smoothstep(-.005,.002,d));
 }
 c=mix(c,float3(.00045,.00068,.0011),smoothstep(.0,.93,drafted(uv,l)));
 return half4(half3(c),60000.h);
}
vertex Fire jetVertex(uint i [[vertex_id]],uint inst [[instance_id]],constant Lens& l [[buffer(1)]],device const Jet* jets [[buffer(0)]]){
 Jet j=jets[inst];
 const float2 corners[]={float2(-1,0),float2(1,0),float2(-1,1),float2(-1,1),float2(1,0),float2(1,1)};
 float2 p=corners[i];
 float3 side=normalize(cross(j.tip.xyz-j.base.xyz,j.base.xyz-l.eye.xyz)+.000001);
 float3 v=mix(j.base.xyz,j.tip.xyz,p.y)+side*p.x*mix(j.base.w,j.tip.w,p.y);
 // Interpolate lateral metres first, then divide by the local radius.
 // Interpolating a rectangle across the cone produces a diagonal seam.
 float radius=mix(j.base.w,j.tip.w,p.y);
 return {project(v,l),float2(p.x*radius,p.y),j.a,radius};
}
fragment half4 jetFragment(Fire j [[stage_in]],constant Lens& l [[buffer(1)]]){
 float x=j.uv.x/j.radius,y=j.uv.y,t=l.info.x,seed=j.a.z;
 float2 uv=float2(x*4+seed,y*6.-t*11);
 if(j.a.w>.5){
  float e=fb(float2(x*3.8+seed,y*7.-t*8.));
  float detail=fb(float2(x*18.+seed,y*22.-t*26.));
  float r=abs(x+(e-.5)*(.065+.37*y));
  float core=bell(r,.25+.16*e)*smoothstep(.0,.171,y)*(1.-smoothstep(.17,.94,y));
  float ribs=.5+.5*sin(57.*x+6.*e+3.*detail);
  float turbulent=smoothstep(.06,.44,e*.52+detail*.39+.34+.08*ribs-y*.57-r*1.13);
  float3 outer=mix(float3(1.86,.186,.012),float3(.095,.254,1.28),j.a.y);
  float3 inner=mix(float3(1.,.71,.24),float3(.77,.62,1.),j.a.y);
  float3 col=(outer*(.41+detail*2.5)*turbulent+inner*core*(.86+2.27*e))*turbulent;
  float filaments=.5+.5*sin(137.*x+14.*detail+8.*e);
  float fine=fb(float2(x*57.+.17*seed,y*32.-23.*t));
  col*=(.48+.51*ribs)*(.55+.54*fine+.29*filaments);
  float hotRim=bell(r-.28-.04*(e-.5),.059)*smoothstep(.1,.45,y)*(1.-smoothstep(.37,.92,y));
  col+=outer*hotRim*(.12+.93*fine);
  float2 ash=float2(x*168.,y*10.-t*31.);
  float glint=hash(floor(ash));
  float spark=bell(fract(ash.x)-.5,.17)*bell(fract(ash.y)-.5,.13)*smoothstep(.963,.997,glint);
  col+=mix(float3(7.3,1.96,.19),float3(2.84,3.1,7.2),j.a.y)*spark*bell(r-.435,.21);
  col+=float3(.26,.72,.94)*j.a.y*bell(r-.31,.14)*(.37+ribs)*turbulent;
  col*=j.a.x*smoothstep(.0,.054,y)*(1.-smoothstep(.67,1.,y));
  return half4(half3(col),0);
 }
 float n=fb(uv),f=fb(uv*float2(1.9,2.7)+float2(0.,t*9.));
 float w=abs(x+(n-.5)*(.056+.24*y));
 float b=smoothstep(.015,.295,n+f*.34-y*.62);
 float shape=exp(-w*w*(8.-4.*y))*(1.-smoothstep(.27+.23*n,1.,y))*b;
 float flame=exp(-w*w*25.)*(1.-y)*b;
 float cell=(.68+.32*sin(18.*sqrt(y+.04)+seed*.13))*(1.-.38*y);
 float shock=pow(max(0.,cos(67.*sqrt(y+.15)+w*6.+.44*n)),3.)*bell(w,.18+.064*cell);
 float3 color=mix(float3(2.75,.38,.039),float3(.22,.46,1.48),j.a.y);
 float3 inner=mix(float3(1.,.77,.31),float3(1.,.69,1.),j.a.y);
 float3 col=color*shape*(.23+1.63*f)*(.51+.61*n)+inner*(flame*2.41+shock*shape*2.27);
 col+=float3(.94,.34,.076)*bell(x,.59)*exp(-y*8.)*(.57-.37*j.a.y);
 float swirl=fb(float2(x*21.+n*2.5,y*19.-t*21.));
 col*=.67+.38*swirl+.17*cell;
 col+=color*(swirl*.85+.41*f)*bell(w-.22*cell,.086)*b*exp(-3.1*y);
 col+=float3(.28,.30,.41)*bell(w,.126)*exp(-4.*y);
 float2 grit=float2(x*93.+seed,y*9.-t*26.);
 float ember=smoothstep(.967,1.,hash(floor(grit)))*bell(fract(grit.x)-.5,.17)*bell(fract(grit.y)-.5,.147);
 col+=mix(float3(5.1,1.66,.11),float3(.71,.82,1.31),j.a.y)*ember*bell(w-.518,.22)*smoothstep(.13,.43,y);
 col*=j.a.x*(1.-smoothstep(.94,1.,y));
 col*=(1.-smoothstep(.69,.99,abs(x)))*smoothstep(.0,.012,y);
 return half4(half3(col),0);
}
constexpr sampler smp(coord::normalized,address::clamp_to_edge,filter::linear);
kernel void integrate(texture2d<half,access::sample> image [[texture(0)]],texture2d<half,access::read_write> accum [[texture(1)]],texture2d<half,access::sample> engraving [[texture(2)]],constant Lens& l [[buffer(0)]],constant uint& pass [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
 float2 dim=float2(image.get_width(),image.get_height()),uv=(float2(p)+.5)/dim;
 float4 v=float4(image.sample(smp,uv));
 float3 col=v.rgb;
 if(v.w<500){
  float rad=clamp(abs(v.w-l.misc.x)*l.misc.y,0.,8.);
  float3 blur=col;float cnt=1.,ao=0.;float2 d=float2(.51,.86);
  for(int i=0;i<14;++i){
   d=float2(-.737*d.x-.676*d.y,.676*d.x-.737*d.y);
   float k=(i+1)/14.;
   float a=max(.7,18.*k*k);
   float z=image.sample(smp,uv+d*a/dim).w;
   float dz=(v.w-z)*dim.y*l.ax.w/v.w;
   ao+=smoothstep(.9,1.8,dz/(a+.5))*(1.-smoothstep(18.,68.,dz));
   if(rad>.4){
    float4 val=float4(image.sample(smp,uv+d*rad*sqrt(k)/dim));
    float q=val.w<v.w-.021?.14:1.;
    blur+=q*val.rgb;cnt+=q;
   }
  }
  col=blur/cnt*exp(-ao*.132);
 }
 if(l.info.z==4.){
  // Integrate how much of a turbulent streamline intersects the actual
  // vehicle mask. Sampling in projected metres prevents stepped silhouettes.
  float2 pt=(uv-.5)*float2(1.77778,1.);
  float t=l.info.x;
  float2 uvFlow=rot(pt,.31);
  float2 advected=uvFlow*float2(3.,18.)-float2(t*6.51,.34*t);
  float streak=fb(advected);
  float fine=fb(advected*float2(3.6,5.4)-float2(3.91*t,0.));
  float edge=0.,dust=0.;
  float rad=.27+.35*streak;
  float2 travel=normalize(float2(-1.,.24+1.02*l.stage.y+.71*(streak-.51)+.26*(fine-.5)));
  float2 bend=float2(-travel.y,travel.x);
  if(v.w>500){
   for(int k=0;k<48;k++){
    float u=(k+.25+.51*hash(float2(p)*.13))/48.;
    float s=.0012+rad*u*u;
    float2 step=travel*s+bend*s*(.35*(fine-.5)+.079*sin(u*14.+streak*4.));
    float z=image.sample(smp,uv+step*float2(.5625,1.)).w;
    if(z<500.){
     edge+=exp(-24.*u)*.43;
     dust+=(1.-u)*(1.-u)*.067;
    }
   }
   float3 trail=mix(float3(1.83,.16,.008),float3(2.41,.67,.052),fine);
   col+=trail*l.info.w*(.36+1.36*streak)*dust*(.16+1.03*fine);
   col+=float3(1.9,.87,.25)*l.info.w*edge;
   float2 plume=rot(pt,.48)*float2(4.,460.)-float2(t*19.5,0.);
   float fleck=bell(fract(plume.x)-.5,.22)*bell(fract(plume.y)-.5,.238);
   col+=float3(1.7,.91,.18)*fleck*smoothstep(.94,.999,hash(floor(plume)))*(.092+4.16*dust);
  }else{
   // Beyond the stagnation line the incandescent boundary follows the tile skin.
   float nearby=0.;
   for(int k=1;k<=16;k++){
    float f=k/16.;
    float z=image.sample(smp,uv+float2(-.018,.081)*f*f).w;
    nearby+=(z>500.?1.:0.)*(1.-f)*.111;
   }
   col+=float3(2.6,.48,.036)*nearby*(.43+1.18*fine)*l.info.w;
  }
 }
 // A second projection of the original hardware in the negative space.
 if(l.punch.z>0.&&v.w>=500.){
  float2 b=(uv-.5)*float2(1.77778,1.);
  float3 g=float3(engraving.sample(smp,uv).rgb);
  float ln=1.-exp(-dot(g,float3(1.,2.,1.)));
  float id=l.stage.w;
  bool white=(l.info.z==1.||l.info.z==5.)&&drafted(uv,l)<.18;
  float edge=smoothstep(.035,.26,abs(uv.x-.5-l.ay.w*.5));
  if(id==24.||id==62.||id==110.)edge=.46+.54*edge;
  float u=clamp((l.stage.x+.12)*.8,.0,1.);
  float gain=l.punch.z*(.28+.72*edge)*(.42+.58*smoothstep(.02,.25,u))*(1.-.52*smoothstep(.83,.99,u));
  if(id>=163.&&id<=171.)gain*=smoothstep(.26,.39,uv.x);
  if(id==230.)gain*=1.-.64*smoothstep(.49,.84,u);
  float band=bell(uv.x+uv.y*.31-u*1.53,.093);
  float2 st=(float2(p)+float2(l.info.y*3.,-u*67.))/60.;
  float2 grid=abs(fract(st)-.5);
  float rules=smoothstep(.484,.497,max(grid.x,grid.y));
  float crosses=bell(length(grid-.49),.054);
  if(white){
   float f=exp(-gain*(ln*2.8+.29*rules+.71*crosses));
   col*=f;col=mix(col,float3(.85,.024,.01),ln*gain*band*.9);
   if(id==14.||id==24.||id==110.){
    float bound=1.12-(id==14.?.584:.677)*l.punch.w+.081*(uv.y-.5);
    float reverse=smoothstep(bound-.001,bound+.001,uv.x);
    float3 canvas=float3(.0047,.0051,.0065)+ln*float3(.46,.54,.63)+.011*rules+.063*crosses;
    float pointer=bell(uv.x-bound,.0013);
    canvas+=band*ln*float3(.427,.01,.007);
    col=mix(col,canvas,reverse);
    col=mix(col,float3(.98,.028,.006),pointer*.9);
   }
  }else{
   float3 glow=ln*float3(.094,.105,.137)+(.007*rules+.023*crosses);
   col+=gain*glow+float3(.124,.009,.004)*band*ln*gain;
  }
 }
 // Alternate between physical finish and measured drawing. Depth gradients
 // keep the linework attached to the model even during a dolly or separation.
 if(l.design.x==1.&&l.design.z>0.){
  float x=uv.x*.82+(1.-uv.y)*.18;
  float d=x-(-.12+1.24*l.design.y);
  float reveal=smoothstep(-.007,.007,d)*l.design.z;
  float band=bell(d,.0026)*l.design.z;
  if(v.w<500.){
   float edge=0.;
   for(int k=0;k<4;k++){
    float2 dir=float2(cos(1.5708*float(k)),sin(1.5708*float(k)));
    float4 adj=float4(image.sample(smp,uv+dir*1.18/dim));
    float z=abs(adj.w-v.w)*dim.y*l.ax.w/v.w;
    edge=max(edge,max(smoothstep(1.35,4.2,z),smoothstep(.08,.5,length(adj.rgb-v.rgb))*.75));
   }
   float3 draft=mix(float3(.77,.795,.813)*(.72+.52*min(.6,col.g)),float3(.025,.037,.053),edge);
   col=mix(col,draft,reveal*.94);
   col=mix(col,float3(1.1,.03,.003),band);
  }else{
   float2 grid=abs(fract((float2(p)+.5)/42.)-.5);
   col*=1.-.071*reveal*smoothstep(.482,.5,max(grid.x,grid.y));
   col=mix(col,float3(.74,.023,.005),band*.64);
  }
 }
 if(l.design.x==2.&&v.w<500.){
  float line=uv.y+.18*uv.x+.1-1.4*l.design.y;
  float amt=bell(line,.0027)*.96+bell(line,.022)*.18;
  col=mix(col,float3(1.33,.026,.004),saturate(amt)*l.design.z);
 }
 if(l.fx.y>0.){
  float2 pt=(uv-.5)*float2(1.77778,1);
  float den=fb(float2(pt.x*3.-l.info.x*.83,pt.y*7.+l.info.x*.36));
  float dust=bell(pt.y-.35+.12*den,.17)*l.fx.y*smoothstep(.13,.82,den)*.68;
  if(l.design.x==3.){
   float2 uvh=float2(abs(pt.x-.13)-l.design.y*.84,pt.y+.15*l.design.y);
   float cloud=fb(uvh*float2(3.5,6.2)+float2(-l.info.x*.4,l.info.x*.44));
   float d=pt.y-.51+.61*cloud+.14*(fb(uvh*34.+cloud)-.5);
   dust=smoothstep(-.05,.19,d)*l.fx.y;
   den=cloud*.46+.28*den+.26*fb(uvh*57.+cloud);
   col+=float3(.52,.21,.063)*dust*bell(pt.x-.106,.23);
  }
  col=mix(col,float3(.95,.85,.71)*(.103+den*den*1.24),saturate(dust));
 }
 // Vapour near the lens passes faster than the clouds. At touchdown, a
 // horizontal sheet of dust follows the outward flow from each engine.
 float id=l.stage.w;
 float u=clamp((l.stage.x+.12)*.8,0.,1.);
 float2 vpt=(uv-.5)*float2(1.77778,1);
 bool falling=id==54.||id==82.||id==86.||id==132.||id==194.||id==214.||id==216.||id==218.;
 bool climbing=id==182.;
 bool pad=id==59.||id==88.||id==137.;
 if(falling||climbing){
  float travel=(falling?1.:-1.)*(u*1.36+l.stage.y*.86);
  float2 drift=rot(vpt,(id==132.||id==214.||id==216.)?-.49:.28);
  float2 mist=drift+float2(.18*travel,travel);
  float2 w=mist*float2(2.9,4.4);
  float fog=cirrus(w+id,l.info.x);
  float amt=smoothstep(.559,.817,fog+.116*abs(drift.x));
  float z=smoothstep(0.,.14,u)*(1.-smoothstep(.84,1.,u));
  float fresnel=bell(drift.x,.51);
  col=mix(col,mix(float3(.27,.37,.51),float3(1.63,1.53,1.29),fog),amt*z*(.55-.38*fresnel)*(v.w<500?.45:1.));
  // Thin, shutter-integrated streaks, increasingly defocused at the lens.
  float2 line=drift*float2(211.,5.3)+float2(0.,travel*5.23);
  for(int j=0;j<2;j++){
   line*=float2(1.81,.67);
   float k=hash(floor(line)+float(j));
   float fade=bell(fract(line.x)-.5,.124+.19*j)*bell(fract(line.y)-.5,.21);
   float m=(v.w>=500?.129:.042)*z*smoothstep(.937,.993,k);
   col+=float3(.96,.92,.85)*fade*m;
  }
 }
 if(pad&&vpt.y>l.fx.x-.34){
  float d=vpt.y-l.fx.x;
  float dx=vpt.x-l.ay.w*.88889;
  if(id==88.)dx=abs(dx)-16./l.eye.w;
  float life=id==137.?smoothstep(.35,.63,u):smoothstep(-.07,.35,u);
  float speed=(life*.31+.21*u)*min(1.34,23./l.eye.w);
  float2 cell=float2(abs(dx)-speed,d);
  float a=fb(cell*float2(8.,16.)+float2(7.8,l.info.x*1.06));
  float b=fb(cell*float2(24.,56.)+a*1.32);
  float h=mix(a,b,.32);
  float ring=bell(cell.x+.029,.24+.19*life);
  float hgt=(.016+.23*h)*(.28+.61*life)*ring;
  float falloff=bell(d-hgt*.16,hgt+.004)*smoothstep(.286,.71,h+.082);
  float opacity=falloff*(1.-.42*life)*min(1.,life*1.94)*ring;
  col=mix(col,mix(float3(.12,.125,.142),float3(1.13,.968,.78),b),opacity);
  float grain=hash(floor(cell*float2(481.,506.)+float2(0.,l.info.x*85.)));
  col+=float3(.98,.67,.41)*smoothstep(.987,1.,grain)*opacity*1.82;
 }

 float3 light=0.;
 for(int k=0;k<8;k++){
  float2 d=float2(cos(float(k)*.7854),sin(float(k)*.7854))/dim;
  light+=max(float3(0.),float3(image.sample(smp,uv+d*3.).rgb)-1.1);
  light+=max(float3(0.),float3(image.sample(smp,uv+d*11.).rgb)-1.8)*.45;
 }
 col+=light*.006;
 col*=1.+l.fx.z*.046;
 if(pass>0)col+=float3(accum.read(p).rgb);
 accum.write(half4(half3(col),1),p);
}
float3 grade(float3 x){
 x=max(float3(0),x-.001);
 return saturate((x*(2.51*x+.03))/(x*(2.43*x+.59)+.14));
}
kernel void composite(texture2d<half,access::read> accum [[texture(0)]],texture2d<float,access::read> art [[texture(1)]],texture2d<half,access::sample> auxA [[texture(2)]],texture2d<half,access::sample> auxB [[texture(3)]],device uchar4 *bytes [[buffer(0)]],constant Lens& l [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
 float2 uv=(float2(p)+.5)/float2(accum.get_width(),accum.get_height());
 float vign=1.-.47*dot(uv-.5,uv-.5);
 float3 raw=float3(accum.read(p).rgb)*(1./16.);
 float3 c=pow(grade(raw*vign*1.06),float3(.45455));
 c=sat(c,l.punch.w>1.&&l.info.z==0.?.71:l.info.z==0.||l.info.z==1.||l.info.z==5.?(l.info.w>.005?.81:.47):.72);
 for(int k=0;k<2;k++){
  float4 window=k==0?l.boxA:l.boxB;
  if(window.z<1||window.w<1)continue;
  float2 pos=(float2(p)+.5-window.xy)/window.zw;
  if(any(pos<0)||any(pos>1.))continue;
  float2 sub=(pos-.5)*float2(min(1.,window.z/window.w*.5625),min(1.,window.w/window.z*1.77778))+.5;
  float3 view=k==0?float3(auxA.sample(smp,sub).rgb):float3(auxB.sample(smp,sub).rgb);
  float3 out=pow(grade(view*.97),float3(.45455));
  c=sat(out,.41);
 }
 float4 ink=art.read(p);
 c=c*(1.-ink.a)+ink.rgb;
 c+=(hash(float2(p)+fract(l.info.x*9.)*29.)-.5)*.010;
 c*=l.fx.w;
 bytes[p.x+p.y*accum.get_width()]=uchar4(uchar3(saturate(c)*255.+.5),255);
}
