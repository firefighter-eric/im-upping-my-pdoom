// Object-anchored finish, filtered by projected footprint in metres. Matching
// tags live in prepare.mjs and data/finishes.json. No noise in screen space.
float3 grainField(texture3d<float> vol,float3 p){
 return (vol.sample(flowSample,p).rgb-.5)*2.;
}
float3 skyReflection(float3 r,float rough,float sw,float style,float y){
 float theta=sw*.94+.07*y;
 float3 rx=float3(cos(theta),0,sin(theta)),ry=float3(0,1,0),rz=cross(rx,ry);
 float w=dot(r,rx),k=dot(r,rz);
 float blur=.028+rough*rough*.91;
 float panel=strip(r,rx,.043,ry,.76,blur)*(.49+.51*bell(w,.043+.79*blur));
 float bounce=strip(r,rz,.107,ry,.78,blur)*(.72+.28*bell(k,.091+blur));
 float softbox=bell(w+.48,.29+rough*.41)*smoothstep(-.55,.6,r.y);
 float top=bell(r.y-.78,.091+blur)*smoothstep(-.71,.61,r.z);
 float paired=bell(abs(w)-.358,.012+.54*blur)+.41*bell(abs(w)-.429,.009+.26*blur);
 float cut=.29+.71*smoothstep(-.673,.404,r.y+.23*k);
 float bar=bell(r.y+.119-.18*k,.022+blur*.34)*smoothstep(-.11,.28,-w);
 float edge=bell(r.y+.361,.026+blur)*smoothstep(.16,.67,abs(k));
 float3 cool=float3(.67,.83,1.),warm=float3(1.,.804,.596);
 float3 c=mix(float3(.061,.073,.099),float3(.16,.21,.27),smoothstep(-.23,.9,r.y));
 c*=.49+.51*smoothstep(.004,.116,abs(r.y-.071));
 c+=cool*(panel*2.43+paired*2.34*cut*(.17+.83*abs(k))+top*2.38+bar*1.51);
 c+=warm*(bounce*1.461+edge*1.319)+float3(.95,.972,1.)*(softbox*1.82);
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
// Height-correlated Smith visibility for an elliptical GGX micro-surface.
// The finite width of the studio keys bounds both principal roughnesses.
float3 studioKey(float3 N,float3 T,float3 V,float3 L,float3 F0,float rough,float aniso,float width){
 float3 B=cross(N,T),H=unit(V+L);
 float nv=max(.013,dot(N,V)),nl=saturate(dot(N,L)),nh=saturate(dot(N,H));
 float a=rough*rough;
 float2 alpha=sqrt(float2(sq(a*(1.-.59*aniso)),sq(a*(1.+1.13*aniso)))+width*width);
 float2 h=float2(dot(T,H),dot(B,H))/alpha;
 float2 l=float2(dot(T,L),dot(B,L))*alpha;
 float2 v=float2(dot(T,V),dot(B,V))*alpha;
 float D=1./max(1.e-6,3.1415926*alpha.x*alpha.y*sq(dot(h,h)+nh*nh));
 float vis=.5/max(.004,nl*sqrt(nv*nv+dot(v,v))+nv*sqrt(nl*nl+dot(l,l)));
 float3 F=F0+(1.-F0)*pow(saturate(1.-dot(H,V)),5.);
 return min(float3(7.25),F*D*vis*nl);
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
 // Derivatives in the un-exploded part prevent either the brushing or the
 // small dark pores from following the camera. Cull subpixel structure even
 // on grazing surfaces and in the smaller picture-in-picture projections.
 float footprint=s.z*l.eye.w/(filmSize.y*l.ax.w);
 float3 dx=dfdx(p),dy=dfdy(p);
 float cell=max(length(dx),length(dy));
 float ystep=abs(dx.y)+abs(dy.y);
 float close=1.-smoothstep(.0028,.012,cell);
 float micro=1.-smoothstep(.00059,.0034,cell);
 float medium=1.-smoothstep(.014,.062,cell);
 float turn=1.-smoothstep(.0019,.009,ystep);
 float lap=1.-smoothstep(.00044,.0021,ystep);
 // For the photovoltaic fingers, integrate physical line area over
 // the pixel in the direction across the cell. Return to the duty-cycle
 // average at long range, before the grid exceeds the Nyquist limit.
 float fingerFrequency=56.9;
 float xw=max(.0001,(abs(dx.x)+abs(dy.x))*fingerFrequency);
 float fd=abs(fract(p.x*fingerFrequency+.5)-.5);
 float wireSpan=.061;
 float fingers=saturate((min(fd+.5*xw,wireSpan)-max(fd-.5*xw,-wireSpan))/xw);
 fingers=mix(fingers,2.*wireSpan,smoothstep(.309,.825,xw));
 float3 axial=unit(s.axis);
 float3 tangent=cross(axial,Ng);
 tangent=dot(tangent,tangent)>1.e-5?unit(tangent):ortho(Ng);
 float3 across=cross(Ng,tangent);
 float3 body=grainField(vol,p*.164+.166);
 float3 fine=grainField(vol,p*float3(.739,3.73,.739)+.44);
 float3 fleck=grainField(vol,p*5.14+.59);
 float3 tool=grainField(vol,p*float3(.293,14.81,.293));
 float3 grit=grainField(vol,p*19.87+.793);
 float band=sin(p.y*293.+.82*body.x+.18*fine.g);
 float thermal=0.,aniso=0.,coat=0.,liner=0.,silicon=0.;
 float3 bump=0.;
 if(tag==6){
  // Two different tool pitches, a rolled seam and heat tint. Interference
  // colour stays low in the mids and breaks up across individual passes.
  float q=p.y*103.34+.085*fine.y+.072*body.b;
  float edge=pow(.5+.5*cos(q),13.)*medium;
  float toolCut=sin(p.y*1376.+.35*fine.y)*lap;
  float streak=.39*fine.r*turn+.61*tool.g*lap;
  float tint=saturate(.47+.427*sin(p.y*4.38+.46*body.r)+.109*body.b+.068*fine.z*turn);
  float3 temper=mix(float3(.182,.23,.292),float3(.39,.294,.202),smoothstep(.08,.84,tint));
  temper=mix(temper,float3(.236,.159,.138),smoothstep(.77,1.,tint)*.68);
  float heatline=pow(.5+.5*cos(q-.39),6.)*medium;
  base=mix(base,temper,.79)*(.942+.091*body.b+.114*streak+.028*toolCut);
  base*=1.-.22*edge-.039*heatline;
  metal=.91;aniso=.67;
  rough=.328+.049*body.x+.079*streak+.038*edge+.026*toolCut;
  bump+=across*(.034*band*turn+.053*toolCut+.034*sin(q)*medium+.061*streak+.038*sin(q)*heatline);
  bump+=tangent*(.006*fine.r*close+.003*tool.b*lap)+body*.008*medium+grit*.009*micro;
  thermal=.123*smoothstep(.28,.92,tint);
  // Inside the divergent section the wall faces the exhaust and takes
  // on a rough, oxidised film. The lip remains a bright machined rim.
  liner=smoothstep(.035,.214,-dot(axial,Ng))*(1.-smoothstep(.755,.98,-dot(axial,Ng)));
  rough=mix(rough,.514+.057*body.g,liner);aniso*=1.-.62*liner;
  base=mix(base,base*float3(.563,.527,.489),liner);metal-=.165*liner;
 }else if(tag==2||tag==8||tag==9||tag==7||tag==19){
  bool milled=tag==9,weld=tag==8,bus=tag==19,copper=tag==7;
  float streak=.59*tool.y*lap+fine.x*turn*.41;
  float spin=sin(p.y*1053.+.74*body.y+.27*fine.b)*lap;
  float curl=sin(p.y*3.71+.28*body.y);
  float3 tint=mix(float3(.757,.895,1.084),float3(1.066,.952,.824),.42+.43*body.g);
  base*=tint*(.965+.097*body.b+.106*streak+.028*spin);
  aniso=milled?.48:.72;
  rough=clamp(rough*.89+.036+.057*body.r+.096*streak+.018*spin,.17,.64);
  bump+=body*(milled?.008:.019)*medium+fine*.009*close+grit*.007*micro;
  bump+=across*(.039*streak+.01*curl*medium+.016*band*turn+.019*spin);
  if(weld){
   float scallop=sin((p.x-p.z)*253.+1.7*body.g)*close;
   base*=mix(float3(.39,.435,.594),float3(.905,.666,.42),.57+.395*fine.r);
   bump+=.098*fleck*close+.066*across*scallop;rough+=.114;aniso=.18;
  }
  if(milled){base*=float3(.94,.98,1.033);rough*=.89;metal=max(metal,.68);}
  if(copper){
   base=mix(base,float3(.693,.285,.118),.44)*(.94+.125*body.z);
   metal=.885;aniso=.58;rough=clamp(rough,.203,.513);
  }
  if(bus){
   if(s.metal<.16){
    // The substrate between cells is a dark dielectric, not silver.
    metal=.081;base=s.col.rgb*float3(.55,.91,1.28);
    rough=.59+.036*body.g;aniso=0.;
   }else{
    bool amber=s.col.r>s.col.b*1.4;
    metal=amber?.687:.84;
    float3 trace=amber?float3(.504,.307,.126):float3(.53,.556,.625);
    base=mix(base,trace,amber?.267:.47);
    aniso=.42;rough=(amber?.315:.218)+.035*body.y+.042*streak;
   }
  }
 }else if(tag==1){
  // Micro-pitted silica. A dry top layer and a dark sintered surface give
  // tile faces a softer rolloff than the carbon weave beside them.
  float pore=smoothstep(.29,.65,fleck.x+fine.y*.33+grit.b*.31*micro);
  float sinter=smoothstep(-.62,.57,body.y*.41+.53*fleck.z+.37*grit.r*micro)*close;
  base=max(.010,base)*(.819+.283*body.x+.261*fleck.g*close+.16*grit.g*micro);
  base*=1.-.53*pore*close;rough=.776+.083*fine.z*close-.096*sinter;metal=.014;
  bump+=.101*fleck*close+.046*fine*medium+.023*body+.126*grit*micro;
  if(l.stage.w==142.)base+=float3(.011,.016,.023)*(1.+.51*body.z+.47*sinter);
 }else if(tag==3||tag==16){
  float u=(p.x+.73*p.z+p.y)*698.,v=(p.x+.73*p.z-p.y)*698.;
  float braid=(cos(u)*cos(v)+.34*sin(.5*u-v))*micro;
  base*=.925+.24*braid+.065*body.r;
  bump+=.042*fleck*close+across*(.081*braid)+tangent*(.069*sin(v)*micro);
  rough=.397+.081*body.x+.08*braid;aniso=.42;
  if(tag==16){metal=.013;rough+=.295;bump+=.138*grit*micro;}
 }else if(tag==4||tag==20){
  bool lens=tag==4;
  base=lens?mix(base,float3(.012,.035,.073),.49):mix(base,float3(.64,.708,.808),.41);
  metal=lens?.35:.953;rough=lens?.095:.123;coat=lens?.71:.04;
  bump+=.002*body;
 }else if(tag==10){
  // Silicon beneath an optical coating, conductor geometry above it.
  float grazing=pow(1.-saturate(dot(Ng,view)),2.);
  float3 shift=mix(float3(.44,.745,1.29),float3(.53,1.15,1.119),grazing);
  base*=shift*(.958+.082*body.r+.066*fleck.y*close);
  silicon=smoothstep(.017,.034,s.col.b);
  float line=fingers*silicon;
  base+=float3(.117,.122,.136)*line;
  rough=.184+.032*body.x+.041*line;metal=.36+.187*line;coat=.381;
  if(silicon<.01){metal=.199;rough=.446;coat=.1;}
  bump+=.003*fine*close;
 }else if(tag==11||tag==5){
  base*=.958+.038*body.b+.025*fine.x*close;
  rough=clamp(rough*.912+.034*body.x+.043*fleck.x*close,.247,.59);metal*=.38;
  bump+=fleck*.022*close+grit*.014*micro+fine*.009*close+body*.004;
  coat=tag==11?.392:.565;
 }else if(tag==12||tag==18){
  // Crumpled metallised insulation. Ridges stay tied to the blanket while
  // its support, foil and stitching separate in the exploded view.
  bool gold=tag==18;
  float3 fold=grainField(vol,float3(p.x+p.y*.347,p.y-.48*p.x,p.z)*1.193);
  float ridge=(.76+.24*sin(7.2*fold.r))*medium;
  metal=gold?.856:.728;rough=.324+.071*fold.g+.048*fleck.b*close;
  if(gold)base=mix(base,float3(.821,.403,.068),.466);
  base*=.908+.081*body.b+.078*fold.g;
  bump+=.079*body+.146*fold*ridge+.079*fleck*close+.057*grit*micro;
 }else if(tag==13){
  base=mix(base,float3(.67,.735,.78),.35+.2*body.r);
  metal*=.47;rough=.614+.117*fine.x*medium;
  bump+=.089*fleck*close+.132*grit*micro;
 }else if(tag==14||tag==17){
  bool dust=tag==17;
  base*=.862+.287*body.x+.164*fine.y*medium+.116*grit.b*micro;
  rough=(dust?.797:.641)+.136*body.r;metal*=dust?.018:.467;
  bump+=.113*fleck*close+.013*body+.095*grit*micro;
 }else if(tag==15){
  base*=.831+.047*body.r+.083*grit.g*micro;
  rough=.617+.043*body.y+.035*fleck.r*close;metal=.008;
  bump+=.024*fleck*close+.053*grit*micro;
 }else{
  bump+=.018*fleck*close;rough+=.032*body.y;
 }
 N=unit(N+bump*smoothstep(.0,.19,dot(N,view)));
 tangent=unit(tangent-N*dot(N,tangent));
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
 float2 rnd=fract(float2(rotate,fract(52.982*fract(dot(sensor.yx,float2(.06711056,-.00583715)))))+float2(7.,3.)*((l.trace.x+.5)/16.));
 float eps=clamp(.064*footprint,.000055,.00168);
 float3 start=s.P+(Ng+.32*view)*eps;
 Transport paths=transport(scene,table,l,start,N,R,key,rim,env,eps,rough,metal,tangent,aniso,rnd);
 float lit=paths.key,side=paths.rim,access=paths.access;
 float3 fill=float3(.786,.883,1.);
 float3 keyTint=float3(1.,.946,.884);
 float3 ambient=(.126+.066*saturate(dot(N,up)))*fill*(.154+.846*access)+paths.ambient*.33;
 float3 diff=ambient+keyTint*1.123*nl*lit+fill*.643*nr*side+.134*max(0.,dot(N,-right-up*.42))*access;
 float3 spec=paths.reflection*(1.-rough*.73)*F*(.52+.48*access);
 spec+=studioKey(N,tangent,view,key,F0,rough,aniso,.116)*keyTint*.541*lit;
 spec+=studioKey(N,tangent,view,rim,F0,rough,aniso,.141)*fill*.705*side;
 spec+=fill*pow(1.-nv,3.)*(.048*access+.521*nr*side+.174*nl*lit);
 float3 col=base*diff*(1.-metal*.91)+spec;
 col+=float3(.17,.087,.036)*thermal*access;
 if(coat>0.){
  float reflectance=(.041+.959*fres)*coat;
  float3 gloss=paths.hit<59999.?paths.reflection:skyReflection(r,.136,sw,style,0.);
  col=col*(1.-reflectance)+gloss*reflectance*(.39+.61*access);
  col+=coat*studioKey(N,tangent,view,key,float3(.042),.136,.0,.116)*keyTint*.479*lit;
 }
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
    col+=float3(.023,.037,.063)*fingers*silicon*(.54+.46*access);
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
   col+=float3(.122,.142,.166)*(.38+1.65*ridge)*nr*lit;
   if(tag==1)col+=float3(.007,.01,.014)*(.45+.55*ridge)*access;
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
   col+=fuel*hotRing*(.105+.148*smoothstep(-.6,.5,body.r));
   col+=liner*warm*fuel*(.148+.047*body.g+.017*band*turn);
   col=mix(col,col*mix(float3(1.052,.832,.69),float3(.74,.914,1.1),tint),warm*.67);
  }
 }else if(hot>0.){
  col+=float3(1,.206,.04)*(max(0.,-N.y)*.63+.04+fres*.31)*hot*exp(-max(0.,p.y)/2.5);
 }
 col*=.965+.047*sin(sw*1.4+p.y*.32);
 float2 st=s.clip.xy/filmSize;
 float ink=drafted(st,l);
 float edge=clamp(length(fwidth(Ng))*1.7,0.,1.);
 float wireMix=dot(col,float3(.25,.63,.12))*.014+edge*.209+(.0037+fres*.066);
 col=mix(col,float3(wireMix),ink);
 float2 previous=s.prev.xy/max(.00001,s.prev.w)*(filmSize*float2(.5,-.5))+(filmSize*.5);
 float2 position=s.clip.xy-l.misc.zw*(filmSize*float2(.5,-.5));
 float2 motion=clamp(previous-position,-2048.,2048.);
 return {half4(half3(clamp(col,.0,35.)),half(s.z)),half4(half3(N),half(rough)),
  half4(half3(base),half(metal)),half4(half2(motion),half(paths.hit),half(s.z*l.eye.w))};
}
