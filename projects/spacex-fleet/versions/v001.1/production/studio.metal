#include <metal_stdlib>
using namespace metal;
struct Lens{
 float4 eye,ax,ay,az; // eye.w = vertical span, ax.w = distance / span, ay.w & az.w = lens shift
 float4 info,fx,misc,design;  // seconds, sweep, lighting mode, strength; deck, dust, pulse, fade; focus, aperture, subpixel
};
struct V{float4 p,n,col;};
struct Surf{float4 clip [[position]];float3 P,N;float4 col;float metal;float3 object;float z;};
struct Quad{float4 clip [[position]];float2 uv;};
struct Jet{float4 base,tip;float4 a;};
struct Fire{float4 clip [[position]];float2 uv;float4 a;};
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
vertex float4 shadowVertex(uint i [[vertex_id]],device const V *v [[buffer(0)]],constant Lens& l [[buffer(1)]],device const float4x4 *poses [[buffer(2)]]){
 float4 a=v[i].p;float3 p=(poses[int(a.w+.5)]*float4(a.xyz,1)).xyz;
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
vertex Surf geometry(uint i [[vertex_id]],device const V *v [[buffer(0)]],constant Lens& l [[buffer(1)]],device const float4x4 *poses [[buffer(2)]]){
 V a=v[i];float4x4 m=poses[int(a.p.w+.5)];float3 p=(m*float4(a.p.xyz,1)).xyz;
 float3 n=normalize((m*float4(a.n.xyz,0)).xyz);
 float4 c=project(p,l);
 return {c,p,n,a.col,a.n.w,a.p.xyz,c.w};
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
 spec+=float3(.9,.94,1.)*pow(1.-nv,3.)*(.06+nr*1.4+.1*nl);
 float3 col=base*diff*(1.-metal*.90)+spec;
 col*=.62+.25*lit;
 if(style==1.||style==5.)col=(col+.039*base+.013*F)*.65;
 if(tag==6)col*=.23+.55*max(0.,-N.y);
 if(style==2.||style==4.){
   col*=float3(.77,.88,1.08);
   col+=float3(1,.6,.28)*pow(saturate(dot(N,normalize(-right*.7-up*.9-back*.28))),2.)*.27;
 }
 if(l.design.w>.5){
  float cells=smoothstep(1.45,2.28,abs(p.x));
  col+=cells*float3(.018,.043,.092)*(.65+.35*noise(p.xy*4.));
  col+=cells*float3(.16,.24,.34)*bell(p.x/l.eye.w+.42*sin(t*4.2),.09);
 }
 float hot=l.info.w;
 if(style==4.){
  float flow=fb(float2(p.y*.65+t*28,a*3.7));
  float shield=smoothstep(.18,.89,-dot(N,up))+.47*fres;
  float thermal=hot*(.48+.99*flow)*(.28+.65*smoothstep(13.,51.,p.y));
  col+=thermal*float3(1.85,.31,.046)*shield;
 }else if(hot>0.){
  float v=max(0.,p.y);
  col+=float3(1,.285,.06)*(max(0.,-N.y)*.8+.10+fres*.42)*hot*exp(-v/3.2);
 }
 col*=.94+.065*sin(sw*1.4+p.y*.32);
 return half4(half3(col),half(s.z));
}
vertex Quad skyVertex(uint i [[vertex_id]]){
 float2 v=float2((i<<1)&2,i&2);return {float4(v*2.-1.,0,1),float2(v.x,1.-v.y)};
}
fragment half4 sky(Quad q [[stage_in]],constant Lens& l [[buffer(1)]]){
 float2 uv=q.uv, p=(uv-.5)*float2(1.77778,1);
 float t=l.info.x,sw=l.info.y,style=l.info.z;float3 c;
 float vign=exp(-dot(p,p)*1.18);
 if(style==1.||style==5.){
   c=float3(.96,.968,.98)*(.87+.48*vign+.23*exp(-sq((p.y-.24)/.12)));
   if(style==5.)c*=1.-.055*smoothstep(.482,.50,abs(fract((p.x+sw*.06)*3.5)-.5));
 }else if(style==2.||style==4.){
   float horizon=p.y-.19-sq(p.x+.14)*.28+.078*sin(sw*.61)+.125*p.x;
   float2 stars=p*380+float2(sw*7.,t*.34);
   float star=hash(floor(stars));
   c=float3(.0013,.0023,.006)+float3(.007,.012,.022)*vign;
   if(star>.994)c+=float3(.65,.79,.98)*bell(length(fract(stars)-.5),.135)*pow(star,200.);
   float3 glow=mix(float3(.098,.29,.58),float3(1.,.43,.12),bell(p.x+.48,.22));
   c+=glow*(.29*exp(-abs(horizon)*14.)+1.25*bell(horizon,.013)+2.1*bell(horizon,.002));
   if(horizon>0.){
    float2 field=float2(p.x+.016*t,sqrt(horizon+.005)*1.6);
    float2 wind=float2(fb(field*2.3),fb(field*3.3-73.));
    field+=.26*(wind-.5);
    float density=.68*fb(field*7.)+.23*fb(field*31.)+.09*fb(field*180.);
    float clouds=smoothstep(.28,.8,density+.25*(fb(field*81.)-.5));
    float3 ground=mix(float3(.018,.059,.103),float3(.57,.67,.74),clouds);
    c+=ground*(.19+.63*bell(p.x+.51,.36))*exp(-horizon*2.);
   }
   if(style==4.)c+=float3(1,.34,.055)*.55*bell(horizon,.09);
 }else if(style==3.||style==6.){
   float2 flow=p*float2(2.2,5.)+float2(sw*.19,t*.033);
   float f=fb(flow+float2(1.7*noise(flow*.65),0.));
   c=mix(float3(.03,.073,.135),float3(.92,.84,.79),smoothstep(-.48,.77,p.y+f*.32));
   c=mix(c,float3(1.,.99,.966),smoothstep(.48,.83,f)*.74);
   c+=float3(1,.61,.34)*.62*bell(length(p+float2(.56,-.08)),.31);
   if(style==6.)c=mix(float3(.013,.03,.074),c*float3(.74,.44,.32),smoothstep(-.55,.6,p.y));
 }else{
   float v=bell(p.y-.12,.30)*bell(p.x+.04,.69);
   c=float3(.002,.0026,.004)+float3(.021,.025,.03)*v+.042*bell(length(p-float2(.5*sin(sw),.05)),.38);
   c+=float3(.017,.02,.024)*bell(p.y-.29,.04)*vign;
 }
 float ground=l.fx.x;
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
  c=mix(c,plane,smoothstep(-.005,.002,d));
 }
 return half4(half3(c),60000.h);
}
vertex Fire jetVertex(uint i [[vertex_id]],uint inst [[instance_id]],constant Lens& l [[buffer(1)]],device const Jet* jets [[buffer(0)]]){
 Jet j=jets[inst];
 const float2 corners[]={float2(-1,0),float2(1,0),float2(-1,1),float2(-1,1),float2(1,0),float2(1,1)};
 float2 p=corners[i];
 float3 side=normalize(cross(j.tip.xyz-j.base.xyz,j.base.xyz-l.eye.xyz)+.000001);
 float3 v=mix(j.base.xyz,j.tip.xyz,p.y)+side*p.x*mix(j.base.w,j.tip.w,p.y);
 return {project(v,l),p,j.a};
}
fragment half4 jetFragment(Fire j [[stage_in]],constant Lens& l [[buffer(1)]]){
 float x=j.uv.x,y=j.uv.y,t=l.info.x,seed=j.a.z;
 float2 uv=float2(x*4+seed,y*6.-t*11);
 if(j.a.w>.5){
  float e=fb(float2(x*3.8+seed,y*7.-t*8.));
  float detail=fb(float2(x*18.+seed,y*22.-t*26.));
  float r=abs(x+(e-.5)*(.065+.37*y));
  float core=bell(r,.25+.16*e)*smoothstep(.0,.171,y)*(1.-smoothstep(.17,.94,y));
  float ribs=.5+.5*sin(57.*x+6.*e+3.*detail);
  float turbulent=smoothstep(.06,.44,e*.52+detail*.39+.34+.08*ribs-y*.57-r*1.13);
  float3 outer=mix(float3(2.2,.234,.017),float3(.14,.29,1.2),j.a.y);
  float3 inner=mix(float3(1.,.71,.24),float3(.77,.62,1.),j.a.y);
  float3 col=(outer*(.41+detail*2.5)*turbulent+inner*core*(.86+2.27*e))*turbulent;
  col*=.57+.43*ribs;
  col+=float3(.26,.72,.94)*j.a.y*bell(r-.31,.14)*(.37+ribs)*turbulent;
  col*=j.a.x*smoothstep(.0,.054,y)*(1.-smoothstep(.67,1.,y));
  return half4(half3(col),0);
 }
 float n=fb(uv),f=fb(uv*float2(1.9,2.7)+float2(0.,t*9.));
 float w=abs(x+(n-.5)*(.09+.34*y));
 float b=smoothstep(.01,.2,n+f*.31-y*.74);
 float shape=exp(-w*w*(8.-4.*y))*(1.-smoothstep(.27+.23*n,1.,y))*b;
 float flame=exp(-w*w*25.)*(1.-y)*b;
 float shock=pow(max(0.,cos(64.*sqrt(y+.17)+w*7.)),3.)*bell(w,.27);
 float3 color=mix(float3(2.75,.38,.039),float3(.22,.46,1.48),j.a.y);
 float3 inner=mix(float3(1.,.77,.31),float3(1.,.69,1.),j.a.y);
 float3 col=color*shape*(.23+1.63*f)*(.51+.61*n)+inner*(flame*2.41+shock*shape*2.27);
 col+=float3(.94,.34,.076)*bell(x,.59)*exp(-y*8.)*(.57-.37*j.a.y);
 col*=j.a.x*(1.-smoothstep(.94,1.,y));
 col*=(1.-smoothstep(.69,.99,abs(x)))*smoothstep(.0,.012,y);
 return half4(half3(col),0);
}
constexpr sampler smp(coord::normalized,address::clamp_to_edge,filter::linear);
kernel void integrate(texture2d<half,access::sample> image [[texture(0)]],texture2d<half,access::read_write> accum [[texture(1)]],constant Lens& l [[buffer(0)]],constant uint& pass [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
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
  // A shell of luminous air trails the heat shield, using the live depth silhouette.
  float2 pt=(uv-.5)*float2(1.77778,1);
  float3 air=0.;
  float streak=fb(pt*float2(3.,26.)-float2(l.info.x*10.,.0));
  if(v.w>500){
   for(int k=1;k<=15;k++){
    float d=float(k)/15.;
    float2 step=float2(-.147,-.076+.066*(streak-.5))*d*d;
    float z=image.sample(smp,uv+step).w;
    if(z<500.)air+=float3(1.27,.18,.019)*(.11*(1.-d)+.035);
   }
   col+=air*l.info.w*(.061+1.23*streak);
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
  float dust=bell(pt.y-.35+.12*den,.17)*l.fx.y*smoothstep(.08,.79,den);
  if(l.design.x==3.){
   float2 uvh=float2(abs(pt.x-.13)-l.design.y*.84,pt.y+.15*l.design.y);
   float cloud=fb(uvh*float2(3.5,6.2)+float2(-l.info.x*.4,l.info.x*.44));
   float d=pt.y-.51+.59*cloud;
   dust=smoothstep(-.05,.19,d)*l.fx.y;
   den=cloud*.87+.13*den;
   col+=float3(.52,.21,.063)*dust*bell(pt.x-.106,.23);
  }
  col=mix(col,float3(.95,.85,.71)*(.27+den*.72),dust);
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
kernel void composite(texture2d<half,access::read> accum [[texture(0)]],texture2d<float,access::read> art [[texture(1)]],device uchar4 *bytes [[buffer(0)]],constant Lens& l [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
 float2 uv=(float2(p)+.5)/float2(accum.get_width(),accum.get_height());
 float vign=1.-.47*dot(uv-.5,uv-.5);
 float3 raw=float3(accum.read(p).rgb)*.25;
 float3 c=pow(grade(raw*vign*1.06),float3(.45455));
 c=sat(c,.79);
 float4 ink=art.read(p);
 c=c*(1.-ink.a)+ink.rgb;
 c+=(hash(float2(p)+fract(l.info.x*9.)*29.)-.5)*.010;
 c*=l.fx.w;
 bytes[p.x+p.y*accum.get_width()]=uchar4(uchar3(saturate(c)*255.+.5),255);
}
