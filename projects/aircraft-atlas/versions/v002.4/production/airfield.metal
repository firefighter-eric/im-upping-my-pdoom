// Analytic apron, a perimeter of hangars, airside poles and a control tower.
// Evaluate the fog behind the buildings at ground level, not at infinity.
float band(float x,float w,float aa){return 1.-smoothstep(w-aa,w+aa,abs(x));}
float3 airport(texture3d<half> noise,float3 eye,float3 d,float3 l,float2 xy,instance_acceleration_structure scene){
 float3 col=sky(d,l)*.72;
 float2 uv=d.xz/max(.04,d.y+.12);
 float f=fb(uv*float2(2.,4.2)+5.4);
 col=mix(col,float3(1.48,1.57,1.74),smoothstep(.46,.77,f)*smoothstep(-.04,.3,d.y)*.75);
 float horizon=atan2(d.x,d.z);
 float mountain=.004+fb(float2(horizon*7.,2.4))*.065+fb(float2(horizon*33.,2.4))*.016;
 col=mix(col,float3(.315,.47,.65),1.-smoothstep(mountain-.004,mountain,d.y));
 mountain=-.006+fb(float2(horizon*9.,4.))*.055+fb(float2(horizon*132.,3.))*.004;
 col=mix(col,float3(.22,.32,.47),1.-smoothstep(mountain-.003,mountain,d.y));
 float distance=d.y>=-.0001?1.e7:-eye.y/d.y;
 float3 p=eye+d*min(3000.f,distance);
 if(distance<2300.){
  float2 uv0=p.xz;
  float2 pc=uv0/5.5;
  float2 seam=abs(fract(pc+.5)-.5);
  float aa=clamp(.00052*distance/max(-d.y,.13),.004,.4);
  float tint=hash(floor(pc+.5));
  float grain=(hash(floor(uv0*35.))-.5)*.06*saturate(1.-aa*6.);
  float3 base=float3(.14,.16,.188)*(.78+.09*tint+.19*n2(pc*1.9)+.11*n2(uv0*.06)+grain);
  base*=1.-.72*band(min(seam.x,seam.y)*5.5,.031,aa)*min(1.,.045/aa);
  float mark=abs(fract((uv0.x-2.)/52.+.5)-.5)*52.;
  float yellow=max(band(mark,.11,aa),band(abs(length(uv0-float2(24,4))-22.),.08,aa)*step(uv0.y,4.)*step(uv0.x,24.));
  float white=band(abs(uv0.y+22.)-.22,.08,aa)+band(mark-14.,.13,aa)*step(.32,fract(uv0.y/8.2));
  base=mix(base,float3(.81,.61,.095),yellow*.81);
  base=mix(base,float3(.81,.85,.83),saturate(white)*.78);
  base*=1.-.24*band(mark-2.2,.41,aa)*fb(uv0*float2(8.,.02));
  float shade=1.;
  if(length(p)<105.){
   shade=blocked(scene,p+float3(0,.003,0),l,98.)?.34:1.;
   shade*=blocked(scene,p+float3(0,.003,0),float3(0,1,0),1.2)?.48:1.;
  }
  float3 surf=base*shade*(1.-.26*exp(-length(uv0)*.083));
  surf+=pow(saturate(dot(l,reflect(d,float3(0,1,0)))),45.)*.34;
  col=mix(surf,float3(.325,.41,.53),smoothstep(35.,780.,distance));
 }
 // Multiple world-space fences of varying radii. Near edge occludes the
 // base of objects on the next, even at steep camera elevation.
 for(int i=2;i>=0;i--){
  float radius=i==2?860.:(i==1?570.:342.);
  float a=dot(d.xz,d.xz),b=dot(eye.xz,d.xz);
  float dist=(-b+sqrt(max(0.f,b*b-a*(dot(eye.xz,eye.xz)-radius*radius))))/max(.0001f,a);
  if(a<.2||dist>=distance)continue;
  float2 co=eye.xz+d.xz*dist;
  float x=atan2(co.x,co.y)*radius+float(i)*86.8;
  float y=eye.y+d.y*dist;
  float slot=floor(x/98.),u=fract(x/98.);
  float rnd=hash(float2(slot,i)),h=5.+rnd*14.-abs(u-.5)*5.;
  float3 wall=float3(.255,.283,.32)*(.70+rnd*.49);
  wall*=1.-.5*step(.5,fract(y/3.4))*step(.16,u)*step(u,.9)*step(.15,fract(x*.29));
  wall*=.84+.16*step(.26,fract(x*1.12));
  if(rnd<.47&&abs(u-.5)<.32&&y<h-3.)wall*=.46+.15*step(.04,fract(x*.14));
  wall+=float3(.21)*band(h-y-.7,.42,.27);
  float3 fog=float3(.33,.43,.57);
  if(i>0&&u>.035&&u<.95&&y<h&&y>=0.)col=mix(wall,fog,i==1?.46:.77);
  float r=abs(fract((x+83.)/1150.)-.5)*1150.;
  if(i==1&&y>0.&&((y<34.&&r<3.)||(y>=31.&&y<39.&&r<6.+(y-31.)*.49)||(y>=39.&&y<40.&&r<11.)||(y<48.&&r<.45)))
   col=y>34.&&y<39.?float3(.09,.143,.23):float3(.38,.45,.5);
  if(i==0){
   float h=fract(x/71.)-.5;
   if(y>0.&&y<19.5&&abs(h)<.0026)col=float3(.14,.2,.28);
   if(abs(y-19.5)<.35&&abs(h)<.027)col=float3(1.1,1.17,1.32);
  }
 }
 return col;
}
