// Two bands of clouds. Footprint grows down the ray, so the smallest
// erosion detail is suppressed in the distance.
float airMass(texture3d<half> tex,float3 p,float detail){
 float3 q=p*float3(1.57,2.1,1.57);
 float3 t=q*.367;
 float regional=N(tex,t)*.18;
 float shape=N(tex,q)*.39+N(tex,q*2.12+3.8)*.211+N(tex,q*4.41-7.)*.104+regional;
 float f=(shape-.486)-.24*max(p.y,0.f)-.21*abs(p.y)-max(0.f,-p.y-.115)*.94;
 if(f<-.14)return 0;
 if(detail>.1)f+=N(tex,q*8.96)*.068+N(tex,q*18.2)*.036+N(tex,q*37.)*.019+N(tex,q*77.)*.01;
 else f+=.062;
 return saturate(f*6.);
}
float3 clouds(texture3d<half> noise,float3 eye,float3 d,float3 l,float t,float2 xy){
 float sun=pow(saturate(dot(l,d)),6.);
 float3 c=mix(float3(.24,.49,.86),float3(.007,.067,.204),pow(saturate(d.y*3.4+.155),.48));
 c+=sun*.52+float3(1.1,.95,.84)*1.5*pow(saturate(dot(l,d)),72.);
 float3 high=d/max(.03,d.y+.14);float f=fb(high.xz*float2(2.4,7.8)+float2(.5,t*.036));
 c=mix(c,float3(.8,.94,1.19),smoothstep(.47,.8,f)*smoothstep(-.08,.18,d.y)*.43);
 if(d.y>-.016)return c;
 float3 start=float3(14.,3.15,23.)+eye*.001+float3(.034,0,.171)*t;
 float L=max(0.f,(start.y-.8)/-d.y),U=min(50.f,(start.y+.37)/-d.y);
 float3 ocean=eye*.001+start+d*(start.y+1.5)/max(-d.y,.02);
 float sea=fb(ocean.xz*.8);
 float3 base=mix(float3(.008,.048,.102),float3(.067,.188,.25),sea*sea);
 base+=pow(saturate(dot(l,reflect(d,float3(0,1,0)))),90.)*float3(1.,.976,.85)*(.2+fb(ocean.xz*63.));
 float3 haze=float3(.079,.19,.38)+sun*.25;
 base=mix(base,haze,.63*exp(d.y*3.));
 float trans=1.;float3 sc=0;
 float jitter=hash(floor(xy));
 float g=L;
 for(int i=0;i<115&&g<U&&trans>.006;i++){
  float step=.018+g*.0031;
  float3 p=start+d*(g+step*jitter);
  float sigma=airMass(noise,p,1);
  if(sigma>.001){
   float shade=airMass(noise,p+l*.065,0)*.73+airMass(noise,p+l*.16,0)*1.01+airMass(noise,p+l*.32,0)*1.35+airMass(noise,p+l*.53,0)*1.67;
   float a=1.-exp(-sigma*step*22.);
   float3 amb=mix(float3(.027,.05,.086),float3(.26,.41,.65),saturate(.24+p.y*1.13));
   float3 color=amb+float3(1.55,1.46,1.31)*(.86+.52*sun)*exp(-shade*1.24);
   color=mix(color,haze,1.-exp(-g*.022));
   sc+=trans*color*a;trans*=1.-a;
  }
  g+=step;
 }
 return mix(c,sc+trans*base,smoothstep(.058,.173,-d.y));
}
