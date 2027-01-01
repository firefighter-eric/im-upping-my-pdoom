// Shot choreography at normal soundtrack speed. Integer indices refer to the rig cues in score.py.
void Shot::direct(){
 const int id=cut.beat;
 const float f=30*t,tail=slip;
 const float drift=.23*u+.34*ramp(-.03,.22,u)+.23*ramp(.34,.58,u)+.20*ramp(.76,1.03,u);
 const float flow=.15*u+.85*ease(u);
 const float arc=.18*u+.38*ramp(-.15,.23,u)+.44*ramp(.57,.96,u);

 auto studio=[&](int look){
  clearView();l.info={t,.37*t+1.71*drift+.5*u,float(look),0};
 };
 auto window=[&](int channel,float x,float y,float w,string name,float k=1.f){
  float v=sm(.04,.21,u)*sm(1,.82,u)*k;
  if(v<.02)return;
  float width=w*min(1.f,1.45f*v),h=w*.561f;
  detail(channel,x+(channel==1?w-width:0.f),y,width,h,name);
 };
 switch(id){
 #include "falcon.h"
 #include "dragon.h"
 #include "steel.h"
 #include "mission.h"
 case 62:{
  studio(1);
  auto &o=add("heavy");
  float left=1-lockTo(63,17),right=1-lockTo(64,15),r=lockTo(64,28),p=lockTo(65,14);
  falcon(o,1,T(-21*left,-33*left,0),0,0);
  falcon(o,2,T(27*right,33*right,0),0,0);
  camera(P{0,35,0},expmix(18,74,r)*(1-.55*tail),-34+63*drift,11-18*flow,70-64*r-8*p-24*tail,2.32,.23);
  l.design={1,sm(0,.65,u),1-sm(.5,.68,u),0};
  type("FALCON HEAVY","重型猎鹰","70 m","三芯并联   /   2 枚侧助推器");
  window(1,997,87,214,"COUPLING");window(2,65,492,237,"3 × 9");
  break;}
 case 86:{
  studio(3);auto& o=add("heavy");const float q=lockTo(87,15);
  for(int i=0;i<32;i++)o.poses[i]=S(0,0,0);
  for(int k:{1,2}){
   float side=k==1?-1:1;
   M tr=T(side*16,6.33+10*(1-flow),0);
   falcon(o,k,tr*T(-side*4.25,0,0),q,1);
   jetsAt(tr,"single",11,.89,0,.52);
  }
  camera(P{-16,12+8*(1-flow),0},18+13*flow,37-64*flow,-12+13*flow,19-21*drift,2.21,-.13);
  l.fx.y=.42*u;window(1,945,81,258,"STRUT");type("BRAKE","着陆腿展开","","",3);break;}
 default:abort();
 }
 l.stage={-.12f+1.25f*u,drift,tick,float(id)};
 if(l.ink.x>.8f)l.stage.x=-.16+1.4f*drift;
 l.punch.x=kick;l.punch.y=slip;
}
void Shot::secondary(){
 const int id=cut.beat;bool A=aux==1;
 clearView();l.info={t,.61*t+2.1*u,float(A?0:1),0};
 float s=.45*u+.55*ramp(.16,.72,u);
 auto detailCam=[&](string key,float span,float tilt=0,float offset=0)->Object&{
  camera(P{0,offset,0},span*(1.23-.35*s),41-127*s,tilt-21+42*s,23-25*progress,2.6);
  return add(key);
 };
 switch(id){
 #include "falcon-insets.h"
 #include "dragon-insets.h"
 #include "steel-insets.h"
 #include "mission-insets.h"
 case 62:if(A){add("heavy");camera(P{2.11f,40.57f,0},2.86-1.43*s,36-54*s,33-45*s,-17+28*s,2.2);}else{add("twentyseven");camera(P{0,.44,0},7.75,0,-78-12*s,17-17*s,3);print(1,1.7,0,.42);}break;
 default:abort();
 }
}
