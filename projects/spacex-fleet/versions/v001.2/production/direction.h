// Shot choreography at normal soundtrack speed. Integer indices are beat IDs.
void Shot::direct(){
 const int id=cut.beat;
 const float f=30*t,tail=slip;
 const float drift=.23*u+.34*ramp(-.03,.22,u)+.23*ramp(.34,.58,u)+.20*ramp(.76,1.03,u);
 const float flow=.15*u+.85*ease(u);
 const float arc=.18*u+.38*ramp(-.15,.23,u)+.44*ramp(.57,.96,u);
 const float front=ramp(cut.start-3,cut.start+7,f);

 auto studio=[&](int look){
  clearView();l.info={t,.37*t+1.71*drift+.5*u,float(look),0};
 };
 auto window=[&](int channel,float x,float y,float w,string name,float k=1.f){
  float v=sm(.04,.21,u)*sm(1,.82,u)*k;
  if(v<.02)return;
  float width=w*min(1.f,1.45f*v),h=w*.561f;
  detail(channel,x+(channel==1?w-width:0.f),y,width,h,name);
 };
 auto punchIn=[&](float amt,float bank){
  float c=(amt*tail+.045*kick)*.8;
  l.ax.w*=1+c;
  float z=bank*(tail-.15*(1-front))*rad;
  P r=l.ax.xyz,s=l.ay.xyz;l.ax.xyz=r*cosf(z)+s*sinf(z);l.ay.xyz=s*cosf(z)-r*sinf(z);
 };
 auto swarm=[&](Object& o,int count,float q,float reach,float extra=0.f){
  for(int n=1;n<=count;n++){
   float a=2.f*M_PI*(n-1)/count;
   float k=q*(1+.21f*cosf(7.43f*n+1.4f*t));
   float angle=a+.44*sin(a*4.3)+q*.49;
   o.poses[n]=T(reach*k*cos(angle),-k*(reach*.96+extra*(1.4+sin(n*43.1))),reach*k*sin(angle))*Y(k*25);
  }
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
 case 66:{
  studio(0);add("heavy");
  float r=lockTo(67,14),q=lockTo(67,9,3);
  camera(P{2.12,38.7+2.41*drift,-.28},2.25+3*r-2.74*q,39-59*drift,42-62*drift,-49+75*flow,1.95,-.17,0,12,-.67);
  l.design={2,u,1,0};window(1,926,104,284,"GRID FIN");
  type("LOCK","侧芯连接机构","","",3);punchIn(.38,23);break;}
 case 68:{
  studio(1);
  auto& o=add("md");
  float q=.98*lockTo(68,9,1)*(1-lockTo(69,11,2));
  o.explode(q,.84,1.25,.139,.25,0,.58,1);
  camera(P{0,.09,0},expmix(.92,3.18,front)*(1-.37*tail),-37+129*arc,-25+30*flow,35+44*flow,2.72,0,.04);
  print(1,1.13-1.38*lockTo(69,17,2),.19,.21);
  window(1,930,85,281,"01   THROAT");window(2,68,434,288,"02   FEED");
  type("MERLIN 1D","梅林发动机","","",4);break;}
 case 70:{
  studio(0);auto& o=add("twentyseven");
  float q=(1-.54*lockTo(70,9,2)-.46*lockTo(71,13,2));
  swarm(o,27,q,2.2,2.6);
  o.explode(q,.46,.12,.28,.15,1,.50,4);
  camera(P{0,1-q*3.1,0},9.2+4.2*q-3.43*tail,43-42*drift,-9-74*drift,29-29*drift,2.37,0,.045);
  print(.968,1.22-1.52*sm(.28,.87,u),-.26,.115);
  type("3 × 9","三组并联","","",3);break;}
 case 72:{
  studio(0);add("twentyseven");
  float s=lockTo(72,8,2);
  camera(P{0,.35,0},8.25+.79*s-5.61*tail,0,-90+24*tail,0,2.6,0,.02);
  type("27","一级发动机","","",3);break;}
 case 73:{
  studio(0);add("heavy");
  // The drums drop out. Tie the change of speed to three close mechanical ticks.
  float k1=lockTo(74,15,2),k2=lockTo(75,9,2),k3=lockTo(76,10,2),k4=lockTo(77,11,2);
  float s=.13*u+.31*k1+.12*k2+.19*k3+.19*k4+.06*tail;
  float length=22+22*s;
  camera(P{-3.1+6.2*s,-.52f-3.1*s,0},expmix(6.5,22.8,s)*(1-.51*k2*(1-k3)-.35*tail),22-42*s+17*k4,-31+29*s,23+22*s-32*k2+29*k4,2.38);
  l.info.x=38.78+.15*(t-38.78)+.33*k1+.21*k2+.42*k3+.31*k4;
  jetsAt(I,"falcon-heavy",length,.623,.02,.47);
  l.punch={0,0,0,.67};break;}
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
 case 66:detailCam("fin",1.6,-14,.12).explode(.48*(1-s),.66,.31,.048);print(1,1.7,0,.56);break;
 case 68:if(A){detailCam("md",1.29,-66);print(.47);}else detailCam("md",.79,15,.38);break;

 default:abort();
 }
}
