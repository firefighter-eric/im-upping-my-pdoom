// Object-anchored finish, filtered by projected footprint in metres. Matching
// tags live in prepare.mjs and data/finishes.json. No noise in screen space.
float3 grainField(texture3d<float> vol,float3 p){
 return (vol.sample(flowSample,p).rgb-.5)*2.;
}
float3 skyReflection(float3 r,float rough,float sw,float style,float y){
 float theta=sw*.94+.07*y;
 float3 rx=float3(cos(theta),0,sin(theta)),ry=float3(0,1,0),rz=cross(rx,ry);
 float w=dot(r,rx),k=dot(r,rz);
 float blur=.018+rough*rough*.72;
 float panel=strip(r,rx,.054,ry,.80,blur);
 float bounce=strip(r,rz,.125,ry,.78,blur);
 float softbox=bell(w+.48,.29+rough*.41)*smoothstep(-.55,.6,r.y);
 float top=bell(r.y-.78,.091+blur)*smoothstep(-.71,.61,r.z);
 float paired=bell(abs(w)-.371,.012+.46*blur)+.48*bell(abs(w)-.411,.011+.29*blur);
 float edge=bell(r.y+.361,.026+blur)*smoothstep(.16,.67,abs(k));
 float3 cool=float3(.67,.83,1.),warm=float3(1.,.804,.596);
 float3 c=mix(float3(.061,.073,.099),float3(.16,.21,.27),smoothstep(-.23,.9,r.y));
 c*=.49+.51*smoothstep(.004,.116,abs(r.y-.071));
 c+=cool*(panel*3.13+paired*3.76*(.17+.83*abs(k))+top*2.56);
 c+=warm*(bounce*1.5+edge*1.47)+float3(.95,.972,1.)*(softbox*2.1);
 c+=float3(.89,.205,.077)*bell(w-.56,.014+blur)*max(0.,-r.z)*1.14;
 if(style==1.||style==5.){
  c+=float3(.286,.31,.352)*(.4+.60*smoothstep(.021,.20,abs(r.y+.32)));
 }else if(style>=2.){
  // Ground, horizon and sun as seen in brushed steel and visor glass.
  float horizon=r.y+.081+.16*r.x;
  float3 earth=mix(float3(.085,.12,.172),float3(.4,.56,.81),smoothstep(-.81,-.15,horizon));
  float3 dome=style==6.?float3(.31,.15,.068):style==3.?float3(.177,.312,.5):float3(.004,.009,.023);
  float3 sky=mix(earth,dome,smoothstep(-blur,blur,horizon));
  sky+=float3(.6,.78,1.)*bell(horizon,.033+blur)*.9;
  c=mix(c,sky,.69);
 }
 return c;
}
float3 ggxLight(float3 N,float3 V,float3 L,float3 F0,float rough){
 float3 H=unit(V+L);
 float nv=max(.013,dot(N,V)),nl=saturate(dot(N,L)),nh=saturate(dot(N,H));
 float a=sq(rough),a2=a*a;
 float D=a2/max(1.e-6,3.1415926*sq(nh*nh*(a2-1.)+1.));
 float vis=.5/max(.004,nl*sqrt(nv*nv*(1.-a2)+a2)+nv*sqrt(nl*nl*(1.-a2)+a2));
 float3 F=F0+(1.-F0)*pow(saturate(1.-dot(H,V)),5.);
 return min(float3(9.),F*D*vis*nl);
}
struct Layer{
 half4 image [[color(0)]],normal [[color(1)]],base [[color(2)]],velocity [[color(3)]];
};
[[early_fragment_tests]] fragment Layer material(Surf s [[stage_in]],constant Lens& l [[buffer(1)]],
 instance_acceleration_structure scene [[buffer(2)]],device const InstanceMaterial* table [[buffer(3)]],
 constant Jet* jets [[buffer(4)]],texture3d<float> vol [[texture(0)]]){
 float3 N=unit(s.N),view=unit(l.eye.xyz-s.P);
 if(dot(view,N)<0)N=-N;
 float3 Ng=N,p=s.object;
 float a=atan2(p.z,p.x);
 float3 base=max(.003,s.col.rgb);
 float metal=saturate(s.metal);int tag=int(s.col.w*.5);
 float rough=clamp(s.col.w-2*tag,.065,.94);
 float t=l.info.x,sw=l.info.y,style=l.info.z;
 float footprint=s.z*l.eye.w/(720.*l.ax.w);
 float close=1.-smoothstep(.003,.029,footprint);
 float micro=1.-smoothstep(.0009,.005,footprint);
 float medium=1.-smoothstep(.025,.085,footprint);
 float3 body=grainField(vol,p*.062+.166);
 float3 fine=grainField(vol,p*float3(.46,2.73,.46)+.44);
 float3 fleck=grainField(vol,p*3.14+.59);
 float3 tool=grainField(vol,p*float3(.112,3.81,.112));
 float band=sin(p.y*202.+1.2*body.x);
 float thermal=0.;
 float3 bump=0.;
 if(tag==6){
  // Refractory nozzle and turned jacket. The fine grooves are in the
  // local shaft direction even during an explosion of the assembly.
  float ring=.5+.5*cos(p.y*100.16+.06*tool.y);
  float run=pow(ring,8.)*medium;
  float tint=.5+.5*sin(p.y*6.13+.55*body.r+.3*body.g);
  float3 alloy=mix(float3(.222,.246,.288),float3(.354,.25,.167),.18+.59*tint);
  base=mix(base,alloy,.71)*(.966+.14*body.b+.086*tool.x*close);
  base*=1.-.17*run;
  metal=.86;
  rough=clamp(.305+.039*body.x+.087*tool.y*close+.036*run,.18,.50);
  bump.y+=.032*band*close+.071*tool.x*micro+.021*sin(p.y*100.16)*medium;
  bump+=body*.014+fine*.009*close;
  thermal=smoothstep(.12,.98,tint)*.21;
 }else if(tag==2||tag==8||tag==9){
  bool milled=tag==9,weld=tag==8;
  float streak=tool.y*micro+fine.x*close*.66;
  float3 tint=mix(float3(.79,.92,1.08),float3(1.047,.961,.847),.45+.49*body.y);
  base*=tint*(.966+.095*body.z+.074*streak);
  rough=clamp(rough*.84+.021+.054*body.x+.087*streak,.14,.62);
  float curl=sin(p.y*3.71+.14*body.y)*.41;
  bump+=body*(milled?.009:.028)*medium+fine*.014*close;
  bump.y+=.023*streak+.015*curl+.009*band*close;
  if(weld){base*=float3(.83,.65,.47);bump+=.088*fleck*close;rough+=.107;}
  if(milled){base*=float3(.963,.996,1.04);rough*=.91;}
 }else if(tag==1){
  float ceramic=hash(floor(p.xy*248.+p.z*119.))-.5;
  float pores=smoothstep(.29,.65,fleck.x+fine.y*.36+ceramic*.32);
  base*=1.+.24*ceramic*close;
  base=max(.011,base)*(.84+.29*body.x+.18*fleck.g*close);
  base*=1.-.38*pores*close;rough=.71+.094*fine.z;metal=.039;
  bump+=.073*fleck*close+.036*fine*medium+.017*body;
  if(l.stage.w==142.)base+=float3(.011,.014,.019)*(1.+.54*body.z);
 }else if(tag==3){
  float braid=cos((p.x+p.y+p.z)*546.)*cos((p.x-p.y+p.z)*537.)*micro;
  base*=.92+.29*braid;
  bump+=.04*fleck*close+float3(.074*braid,.048*braid,0.);
  rough=clamp(.398+.105*body.x+.063*braid,.23,.65);
 }else if(tag==4){
  base=mix(base,float3(.026,.069,.128),.32);metal=.55;rough=.102;
  bump+=.001*body;
 }else if(tag==7){
  base*=float3(1.22,.881,.656)*(.94+.13*body.z);
  rough=clamp(rough*.77+.063*fine.x*close,.17,.51);
  bump+=fine*.023*close;
 }else if(tag==10){
  base*=float3(.51,.79,1.29);
  float trace=pow(.5+.5*cos(358.*p.x),18.)*close;
  base+=float3(.13,.14,.171)*trace;
  rough=.157+.04*body.x;metal=.46;bump+=.004*fine;
 }else if(tag==11||tag==5){
  base*=.952+.035*body.b+.026*fine.x*close;
  rough=clamp(rough*.89+.031*body.x,.22,.56);metal*=.53;
  bump+=fleck*.021*micro+fine*.008*close+body*.003;
 }else if(tag==12){
  rough=.29+.068*fine.z;metal=max(.59,metal);
  bump+=.23*body+.148*fine*close;
 }else if(tag==13){
  base=mix(base,float3(.67,.735,.78),.35+.2*body.r);
  metal*=.57;rough=.53+.11*fine.x;bump+=.06*fleck*close;
 }else if(tag==14){
  base*=.83+.35*body.x+.17*fine.y;rough=.55+.24*body.r;
  bump+=.076*fleck*close;
 }else{
  bump+=.013*fleck*close;rough+=.027*body.y;
 }
 N=unit(N+bump*smoothstep(.0,.19,dot(N,view)));
 rough=clamp(rough,.086,.933);
 float3 R=reflect(-view,N);
 float3 back=-l.az.xyz,right=l.ax.xyz,up=l.ay.xyz;
 float3 r=float3(dot(R,right),dot(R,up),dot(R,back));
 float3 env=skyReflection(r,rough,sw,style,p.y/max(1.,l.eye.w));
 float3 key=unit(-.72*right+(.88+.27*sin(sw))*up+.56*back);
 float3 rim=unit(.85*right+up-.77*back);
 float nv=saturate(dot(view,N)),nl=saturate(dot(N,key)),nr=saturate(dot(N,rim));
 float fres=pow(1.-nv,5.);
 float3 F0=mix(float3(.043),base,metal);
 float3 F=mix(F0,max(F0,float3(.96-rough*.52)),fres);
 float2 sensor=floor(s.clip.xy);
 float rotate=fract(52.982*fract(dot(sensor,float2(.06711056,.00583715))));
 float2 rnd=fract(float2(rotate,hash(sensor+51.17))+float2(7.,1.)*((l.trace.x+.5)/16.));
 float eps=clamp(.064*footprint,.000055,.00168);
 float3 start=s.P+(Ng+.32*view)*eps;
 Transport paths=transport(scene,table,l,start,N,R,key,rim,env,eps,rough,metal,sensor,rnd);
 float lit=paths.key,side=paths.rim,access=paths.access;
 float3 fill=float3(.786,.883,1.);
 float3 keyTint=float3(1.,.946,.884);
 float3 ambient=(.126+.066*saturate(dot(N,up)))*fill*(.154+.846*access)+paths.ambient*.33;
 float3 diff=ambient+keyTint*1.123*nl*lit+fill*.643*nr*side+.134*max(0.,dot(N,-right-up*.42))*access;
 float3 spec=paths.reflection*(1.-rough*.73)*F*(.52+.48*access);
 spec+=ggxLight(N,view,key,F0,min(1.,rough+.137))*keyTint*.71*lit;
 spec+=ggxLight(N,view,rim,F0,min(1.,rough+.164))*fill*.83*side;
 spec+=fill*pow(1.-nv,3.)*(.061*access+.64*nr*side+.19*nl*lit);
 float3 col=base*diff*(1.-metal*.91)+spec;
 col+=float3(.17,.087,.036)*thermal*access;
 if(tag==11||tag==5)col+=.053*skyReflection(r,.143,sw,style,0.)*(.32+.68*access);
 if(tag==4||tag==10)col+=float3(.026,.084,.159)*bell(r.y-.12,.147)*access;
 if(style==1.||style==5.)col=(col+.048*base+.012*F)*.706;
 else if(style==2.||style==4.){
  col*=float3(.77,.894,1.08);
  col+=float3(1,.53,.259)*pow(saturate(dot(N,unit(-right*.7-up*.9-back*.28))),2.)*.29*access;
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
  col+=float3(.49,.71,.94)*caustic*(.02+.48*metal+.31*fres)*(.246*access+.754*lit);
  col+=float3(.90,.66,.45)*pow(saturate(dot(R,normalize(right*.81+up*.24+back*sweep))),45.)*.138;
  col+=float3(.041,.05,.063)*nr*(.32*side+.68*metal*side);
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
 }else if(l.trace.y>.5){
  col+=1.46*plumeLighting(scene,l,jets,s.P,start,N,R,F,base,metal,rough,eps,rnd);
  if(tag==6||tag==9){
   float tint=jets[0].a.y;
   float3 fuel=mix(float3(1.,.277,.064),float3(.159,.457,1.),tint);
   // Emissive metal immediately around the heated exit, fading up the jacket.
   float dist=1.e4;
   for(int i=0;i<int(l.trace.y);i++){
    Jet j=jets[i];if(j.a.w>1.5)continue;
    float3 offset=(s.P-j.base.xyz)/j.base.w;
    dist=min(dist,dot(offset,offset));
   }
   float warm=exp(-max(0.,dist-.81)*.328)*hot;
   col+=fuel*warm*((tag==6?.118:.031)+.226*pow(1.-nv,2.));
   float hotRing=hot*exp(-max(0.,dist-.97)*1.49);
   col+=fuel*hotRing*(.123+.158*smoothstep(-.6,.5,body.r));
   col=mix(col,col*mix(float3(1.052,.832,.69),float3(.74,.914,1.1),tint),warm*.67);
  }
 }else if(hot>0.){
  col+=float3(1,.206,.04)*(max(0.,-N.y)*.63+.04+fres*.31)*hot*exp(-max(0.,p.y)/2.5);
 }
 col*=.965+.047*sin(sw*1.4+p.y*.32);
 float2 st=s.clip.xy/float2(1280,720);
 float ink=drafted(st,l);
 float edge=clamp(length(fwidth(Ng))*1.7,0.,1.);
 float wireMix=dot(col,float3(.25,.63,.12))*.014+edge*.209+(.0037+fres*.066);
 col=mix(col,float3(wireMix),ink);
 float2 previous=s.prev.xy/max(.00001,s.prev.w)*float2(640.,-360.)+float2(640.,360.);
 float2 position=s.clip.xy-l.misc.zw*float2(640.,-360.);
 float2 motion=clamp(previous-position,-2048.,2048.);
 return {half4(half3(clamp(col,.0,35.)),half(s.z)),half4(half3(N),half(rough)),
  half4(half3(base),half(metal)),half4(half2(motion),half(paths.hit),half(s.z*l.eye.w))};
}
