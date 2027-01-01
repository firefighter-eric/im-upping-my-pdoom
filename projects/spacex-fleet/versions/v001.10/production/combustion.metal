// Band-limited periodic value fields, used for both mill finish and advected
// gas. A single immutable table, generated once from integer coordinates.
uint mixBits(uint x){
 x^=x>>16;x*=0x7feb352du;x^=x>>15;x*=0x846ca68bu;x^=x>>16;return x;
}
float rnd01(uint u){return float(mixBits(u)>>8)*(1./16777216.);}
float lattice(uint3 p,uint mask,uint channel){
 p=p&mask;return rnd01(p.x+129u*p.y+17471u*p.z+27583u*channel);
}
float periodic(float3 p,uint count,uint channel){
 p*=float(count);uint3 i=uint3(floor(p));float3 f=fract(p);
 f=f*f*(3.-2.*f);uint n=count-1;
 float x0=mix(lattice(i,n,channel),lattice(i+uint3(1,0,0),n,channel),f.x);
 float x1=mix(lattice(i+uint3(0,1,0),n,channel),lattice(i+uint3(1,1,0),n,channel),f.x);
 float x2=mix(lattice(i+uint3(0,0,1),n,channel),lattice(i+uint3(1,0,1),n,channel),f.x);
 float x3=mix(lattice(i+uint3(0,1,1),n,channel),lattice(i+1,n,channel),f.x);
 return mix(mix(x0,x1,f.y),mix(x2,x3,f.y),f.z);
}
kernel void generateFlow(texture3d<float,access::write> volume [[texture(0)]],uint3 i [[thread_position_in_grid]]){
 float3 q=(float3(i)+.5)/128.;
 volume.write(float4(periodic(q,8,1),periodic(q,16,2),periodic(q,32,3),periodic(q,64,4)),i);
}
struct Hull {float4 clip [[position]];uint jet [[flat]];};
struct Ash {float4 clip [[position]];float2 local;float3 colour;float depth;};
// Conservative, closed hull. Only rasterise its exit surface. The proxy
// carries no flame texture. Its projected edges never define the gas.
vertex Hull jetVertex(uint i [[vertex_id]],uint index [[instance_id]],
 constant Lens& l [[buffer(1)]],constant Jet* jets [[buffer(0)]]){
 Jet j=jets[index];
 uint sector=i/12,corner=i%12;
 const uint map[]={0,1,2, 2,1,3, 4,1,0, 5,2,3};
 uint k=map[corner];bool end=k==2||k==3||k==5;
 float3 axis=unit(j.tip.xyz-j.base.xyz);
 float3 tx=ortho(axis),ty=cross(axis,tx);
 float a=float(sector+(k&1u))*(6.2831853/12.);
 float lengthM=length(j.tip.xyz-j.base.xyz),r=j.base.w;
 float z=end?lengthM:-1.04*r;
 float radius=(1.43*r+j.tip.w*z)*1.09;
 float3 p=j.base.xyz+z*axis;
 if(k<4)p+=radius*(tx*cos(a)+ty*sin(a));
 return {project(p,l),index};
}
float3 viewingRay(float2 frag,constant Lens& l){
 float2 xy=frag/filmSize*float2(2,-2)+float2(-1,1);
 xy-=float2(l.ay.w,l.az.w)+l.misc.zw;
 return unit(l.az.xyz*l.ax.w+l.ax.xyz*xy.x*.88888889+l.ay.xyz*xy.y*.5);
}
// Intersect a ray with the two planes and a tight truncated cone in units
// of the exit radius. The depth carried by the opaque pass terminates the
// integral inside bells, behind the launch mount, at the deck or at the
// receiving stage. The ray can enter from behind an oblique rim.
void halfSpace(float origin,float velocity,thread float& lo,thread float& hi){
 if(abs(velocity)<.000001){if(origin<0.)hi=-1.;return;}
 float cut=-origin/velocity;
 if(velocity>0.)lo=max(lo,cut);else hi=min(hi,cut);
}
float2 interval(float3 p,float3 d,float span,float slope,float limit){
 float lo=0.,hi=limit;
 halfSpace(p.z+.87,d.z,lo,hi);halfSpace(span-p.z,-d.z,lo,hi);
 float m=dot(d.xy,d.xy)-sq(slope*d.z);
 float b=dot(p.xy,d.xy)-(1.32+slope*p.z)*slope*d.z;
 float c=dot(p.xy,p.xy)-sq(1.32+slope*p.z);
 float delta=b*b-m*c;
 if(delta<0.&&m>0.)return float2(1.,0.);
 if(abs(m)<.0000001)halfSpace(-c,-2.*b,lo,hi);
 else if(delta>0.){
  float root=sqrt(delta);
  float near=(-b-root)/m,far=(-b+root)/m;
  if(m>0.){lo=max(lo,near);hi=min(hi,far);}
  else if(d.z>0.)lo=max(lo,near);else hi=min(hi,far);
 }
 return float2(lo,hi);
}
fragment half4 jetFragment(Hull in [[stage_in]],constant Lens& l [[buffer(1)]],
 constant Jet* jets [[buffer(4)]],texture3d<float> vol [[texture(0)]],half4 behind [[color(0)]]){
 Jet j=jets[in.jet];float r=j.base.w;
 float3 axis=unit(j.tip.xyz-j.base.xyz);
 float3 tx=ortho(axis),ty=cross(axis,tx);
 float3 rayDir=viewingRay(in.clip.xy,l);
 float3 eye=(l.eye.xyz-j.base.xyz)/r;
 float3 p=float3(dot(eye,tx),dot(eye,ty),dot(eye,axis));
 float3 d=float3(dot(rayDir,tx),dot(rayDir,ty),dot(rayDir,axis));
 float span=length(j.tip.xyz-j.base.xyz)/r;
 float limit=float(behind.w)*l.eye.w/(r*dot(rayDir,l.az.xyz));
 if((l.stage.w==59.||l.stage.w==88.||l.stage.w==137.||l.stage.w==888.)&&rayDir.y<-.001&&l.eye.y>0.)
  limit=min(limit,-l.eye.y/(rayDir.y*r));
 float2 range=interval(p,d,span,j.tip.w,limit);
 if(range.y<=range.x)return 0.h;
 bool wake=j.a.w>1.5,bank=j.a.w>.5&&!wake;
 float blue=j.a.y,seed=j.a.z;
 float now=l.info.x;
 float roll=fract(52.982*fract(dot(floor(in.clip.xy),float2(.06711056,.00583715)))+l.trace.x*.4375+seed);
 bool quick=l.trace.z<0.;
 int steps=quick?(bank?(abs(d.z)>.77?14:10):wake?14:28):l.trace.z>.5?36:(bank?(abs(d.z)>.77?38:30):wake?42:60);
 float ds=(range.y-range.x)/float(steps);
 float3 start=p+d*(range.x+ds*roll);
 float3 result=0.;float trans=1.;
 float phase=now*(wake?3.45:8.7)+seed;
 float3 hot=mix(float3(1.,.461,.109),float3(.231,.665,1.),blue);
 float3 mid=mix(float3(1.,.162,.012),float3(.041,.274,1.),blue);
 float3 fringe=mix(float3(.65,.057,.006),float3(.083,.108,.694),blue);
 float3 white=mix(float3(1.,.887,.61),float3(.65,.868,1.),blue);
 for(int n=0;n<steps;n++){
  float3 s=start+d*(float(n)*ds);
  float z=max(0.,s.z),travel=z/span;
  float onset=wake?smoothstep(.41,max(.77,min(r>2.8?1.84:3.22,span*.66+.4)),z):smoothstep(-.84,-.13,s.z);
  float entry=smoothstep(-.31,1.04,z);
  float fade=1.-smoothstep(wake?.42:.50,1.,travel);
  float shear=smoothstep(.01,6.5,z);
  float3 v=float3(s.xy/(1.+.039*z),(s.z-.81*phase)*.48);
  v.z+=seed*.76;
  v.xy+=.029*sin(z*.63+float2(seed,seed*3.)-.77*now)*z*entry;
  float4 a=vol.sample(flowSample,v*.152+seed*.173)-.5;
  float4 b=vol.sample(flowSample,v.yzx*float3(.321,.221,.393)+float3(.067*now,-.081*now,.424*seed)+.161*a.xyz)-.5;
  float4 c=quick&&bank?b.zwxy:vol.sample(flowSample,float3(v.xy*1.14,(v.z+.099*now)*.56)+float3(.091*b.rg,.084*a.r)+seed*.81)-.5;
  float swirl=.77*c.r+.46*c.g+.29*c.b+.21*c.a;
  float2 warp=(float2(a.r,a.g)+.56*float2(b.g,b.r)+.26*float2(a.b,b.b));
  float2 q=s.xy+warp*(wake?.81+.195*z:(.123+.132*z)*entry);
  float striation=b.g+.48*b.b+.31*b.a+.29*a.b;
  float radialBreakup=.12*swirl+.074*striation;
  float rad=length(q)+entry*(1.+.28*z)*radialBreakup;
  float waves=a.r+.52*a.g+.25*a.b+.19*a.a+.34*b.r+.21*b.g;
  float wobble=.89*waves+.77*striation+.32*swirl;
  float shell=1.+j.tip.w*.75*z;
  float rho=rad/shell;
  float fire=0.,heat=0.,whiteHot=0.;
  if(!wake){
   // Expanding shear layer, standing compression cells, and an optically
   // thinner violet/orange mantle. Fade turbulence to zero *inside* the lip.
   float cell=(z+.024*z*z)/(2.91+.43*blue)+.023*sin(phase*1.77)+.029*wobble*entry;
   float cone=.649+.137*cos(z*2.19)*exp(-.18*z);
   float inner=.693+min(0.,s.z)*.27;
   float neck=mix(inner,cone,smoothstep(-.18,.53,s.z));
   float front=1.-smoothstep(neck*.41,neck+.087+.23*shear,rad/(1.+.04*z));
   float shoulder=1.-smoothstep(.483,.956,rho+.18*wobble*entry);
   float diamonds=abs(fract(cell+.5)-.5)*2.;
   float crossSection=rad/(.559+.03*z);
   float shock=bell(crossSection-diamonds,.195+.214*shear)*exp(-.297*z)*entry;
   float compression=bell(diamonds,.263)*bell(rad,.369)*exp(-.236*z)*entry;
   float sheet=.26+.74*smoothstep(-.19,.85,.93*striation+.52*swirl+waves+.17);
   float breakup=mix(.77+.23*sheet,.31+1.22*sheet,entry);
   float streak=breakup*(.91+.35*striation*entry+.21*waves);
   float plasma=bell(rad-.732-.04*sin(4.56*z),.039+.05*z)*exp(-.56*z);
   float fuel=bell(rho-.82,.057+.052*shear)*smoothstep(.025,.927,.47+wobble);
   float filaments=bell(fract(2.48*waves+.65*swirl+1.2*b.b)-.5,.16);
   float vein=filaments*bell(rho-.68,.261)*(.44+.56*sheet);
   float stripes=sin(76.*s.x+39.*s.y+6.21*waves+entry*(5.44*b.b+7.36*striation));
   if(!quick&&!bank){
    float4 micro=vol.sample(flowSample,float3(v.xy*2.68,(v.z+.131*now)*.89)+.061*b.gbr)-.5;
    float strand=bell(micro.r+micro.g*.56+micro.b*.26+.32*swirl,.081);
    stripes+=.49*(micro.g+micro.b*.5)+1.32*(strand-.26);
    wobble+=.24*micro.r;
   }
   float ribs=.081*stripes*front+.112*swirl*front;
   float ribbon=pow(saturate(1.-abs(.51*waves+.49*striation+.24*b.z+.13*swirl)),13.);
   ribs+=ribbon*shoulder*.128*entry;
   float coreRadius=.48+.078*sin(z*2.16+.77)+.089*waves*entry;
   float core=bell(rad,coreRadius)*exp(-z*.143);
   float column=.51*front*exp(-z*(bank?.179:.091))*streak+core*.172;
   float tailNoise=smoothstep(-.42,.47,wobble+.29-.56*travel+.27*(1.-rho));
   float ring=bell(rho-.783,.112+.154*shear);
   fire=.076*shoulder+column*(1.+.59*waves*shear)+(.174+shear*.53)*ring*tailNoise*entry;
   fire+=.27*plasma+.43*fuel*entry+.189*vein*entry+.032*sheet*shoulder+ribs;
   fire+=(.946*shock+1.53*compression)*(.81+.17*blue);
   // Bring out the separate near-field cores on an axial group view.
   // Narrow the turbulent skirt before the jets have fully merged.
   if(bank){
    float lip=exp(-.41*z);
    float axial=smoothstep(.57,.91,abs(d.z));
    fire*=1.-(.145+.246*axial)*lip*smoothstep(.46,.891,rho);
    fire+=.314*core*lip*(.62+.38*axial);
   }
   fire*=mix(1.,.18+1.22*tailNoise,smoothstep(.12,.74,travel));
   heat=saturate(.095+.43*front+.085*shoulder+.27*waves+.24*swirl-.42*travel-.16*shear+.376*shock+.146*core+.134*stripes);
   whiteHot=saturate((.178*sq(front)+.782*shock+1.46*compression+.3*entry*striation+.26*vein+.35*core)*exp(-z*.087));
   fire*=1.-smoothstep(.87,1.15,length(s.xy)/(1.+j.tip.w*z));
  }else{
   // Continuous entrainment region behind each group of engines.
   float center=exp(-rho*rho*2.42);
   float border=1.-smoothstep(.58,1.11,rho+.23*wobble);
   float rolling=smoothstep(-.47,.47,.21+wobble-.396*travel);
   float ribbon=pow(saturate(1.-abs(waves+.55*striation+.21*swirl)),6.);
   fire=(.096+.995*rolling)*(.734*center+.385*border)*(.86+.606*striation+.31*swirl+.29*ribbon);
   fire*=1.-smoothstep(.78,1.19,length(s.xy)/(1.+j.tip.w*z));
   heat=saturate(.17+center*.62+.47*waves-.41*travel+.1*ribbon);
   whiteHot=.37*center*rolling+.08*border*ribbon;
  }
  fire=max(0.,fire)*onset*fade;
  float3 emit=mix(fringe,mid,smoothstep(.02,.37,heat));
  emit=mix(emit,hot,smoothstep(.27,.86,heat));
  emit=mix(emit,white,whiteHot);
  float density=fire*(wake?.566:bank?.419:.85)/(1.+.092*z);
  float opacity=1.-exp(-density*ds*.47);
  float3 lip=mix(float3(.98,.32,.071),float3(.196,.41,1.),blue);
  emit+=lip*bell(rad-.749,.055+.10*z)*2.07*exp(-.77*z);
  float3 edgeTint=mix(float3(.38,.553,.98),float3(.43,.831,.96),blue);
  emit+=edgeTint*bell(rad-.806,.043+.055*z)*.68*exp(-1.82*z);
  result+=trans*emit*opacity*(wake?4.17:bank?3.68:4.83);
  trans*=1.-opacity;
 }
 // Local radiance shoulder keeps the interior of grouped nozzles distinct.
 float scale=1./(1.+.116*max(result.r,max(result.g,result.b)));
 if(wake)result*=1.-.226*smoothstep(.489,.96,abs(d.z));
 return half4(half3(result*j.a.x*mix(scale,1.,blue*.69)),0);
}
// Every mote is born in a nozzle's local frame. Curved ballistic motion,
// life, radiance and blur depend on absolute time, never on frame history.
vertex Ash sparkVertex(uint i [[vertex_id]],uint instance [[instance_id]],
 constant Lens& l [[buffer(1)]],constant Jet* jets [[buffer(0)]]){
 constant Jet& j=jets[instance/768u];uint n=instance%768u;
 bool wake=j.a.w>1.5,bank=j.a.w>.5&&!wake;
 uint seed=instance*149u+147u;
 float life=(.416+.336*rnd01(seed))*(wake?1.29:1.);
 float step=l.info.x/life+rnd01(seed+1);
 float a=fract(step);
 seed+=uint(floor(step))*6437u;
 bool spark=rnd01(seed+2)>(j.a.y>.45?.969:.793);
 uint total=wake?650u:bank?88u:768u;
 if(n>total)return {float4(-3.,-3.,0.,1.),float2(0),float3(0.),0.};
 float3 axis=unit(j.tip.xyz-j.base.xyz),tx=ortho(axis),ty=cross(axis,tx);
 float radius=j.base.w;
 float span=length(j.tip.xyz-j.base.xyz);
 float start=wake?min(span*.46,radius*.98):radius*.03;
 float z=mix(start,span,a*(.81+.19*a));
 float angle=rnd01(seed+4)*6.2831853;
 float spread=rnd01(seed+5);
 float spin=.37*sin(5.4*a+angle*3.)*a;
 float3 radial=tx*cos(angle+spin)+ty*sin(angle+spin);
 float dist=radius*(.729+.214*rnd01(seed+6))+z*(.062+(wake?.122:.178)*spread);
 dist+=radius*.13*sin(14.*a+seed*.005)*a;
 float3 pos=j.base.xyz+axis*z+radial*dist;
 float speed=spark?.91:(wake?1.96:1.28);
 float3 path=axis+radial*(.055+.15*spread);
 float3 side=unit(cross(path,l.eye.xyz-pos));
 float width=min(radius,1.13)*(spark?.0037+.0059*rnd01(seed+7):.019+.06*spread);
 width=max(width,l.eye.w*(.00112/sqrt(pixelsPerPoint)));
 float stretch=min(radius,1.38)*(.021+.073*rnd01(seed+8))+span*.00144;
 const float2 corners[]={float2(-1,-1),float2(1,-1),float2(-1,1),float2(-1,1),float2(1,-1),float2(1,1)};
 float2 q=corners[i];
 float4 h=project(pos+path*stretch*q.y*speed+side*width*q.x,l);
 float3 tint=mix(float3(1.,.28,.047),float3(.37,.52,1.),j.a.y);
 float value=spark?1.61+3.76*rnd01(seed+9):.116+.32*rnd01(seed+10);
 value*=smoothstep(.018,.17,a)*(1.-smoothstep(.38,.96,a))*(wake?.53:bank?.68:1.);
 return {h,q,tint*value*j.a.x,h.w};
}
fragment half4 sparkFragment(Ash q [[stage_in]],half4 behind [[color(0)]]){
 if(q.depth>float(behind.w))return 0.h;
 float w=exp(-dot(q.local,q.local)*4.89);
 return half4(half3(q.colour*w),0);
}
