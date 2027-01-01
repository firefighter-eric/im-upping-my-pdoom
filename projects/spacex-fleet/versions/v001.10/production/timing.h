// Macro inserts: real camera travel through a paused assembly. Nothing samples
// the movie at a different rate. Small changes of parallax beat a long freeze.
void Shot::race(M axis,float radius,float spread){
 const float d=spread;
 M base=axis*S(radius,radius,radius);
 auto &a=add("collar",base);
 a.poses[1]=base*T(0,.14*d,0)*Y(7*d);
 a.poses[2]=base*T(0,.31*d,0);
 for(int i=0;i<36;i++){
  float wind=.6+.4*cosf((i*10.-49)*rad);
  float z=d*(.014+.074*wind),r=.978;
  M frame=base*Y(i*10),restore=T(0,0,-r)*Y(-i*10);
  a.poses[3+i]=frame*T(0,d*(.43+.19*wind),r+z*.42)*X(d*wind*8)*restore;
  a.poses[39+i]=frame*T(0,d*(.78+.34*wind+.045*(i%3)),r+z)*X(d*wind*14)*Y(d*(39+29*(i%4)))*restore;
 }
}
bool Shot::suspend(){
 const int id=cut.beat;
 const float f=fps*t;
 const float drift=travel;
 auto stop=[&](int beat,float length){
  float end=beatF.at(beat);
  return arrive(end,length);
 };
 auto attack=[&](int n,float length){
  const float start=beatF.at(n);
  return ramp(start,start+length*cadence,f);
 };
 auto studio=[&](int mode=0){
  l.fx={2,0,0,1};
  l.info={t,.32f+id*.72f+.39f*drift,float(mode),0};
  l.punch={0,0,0,2};
  l.stage={-.12f+1.25f*u,drift,0,float(id)};
 };
 switch(id){
 case -1:{
  studio();
  // From a single pump line, throw the stack apart on the first kick.
  float a=ramp(beatF.at(0)-10,beatF.at(0)+12,f),c=lockTo(7,10,2),e=stop(8,6);
  float z=a*(1-c);
  auto &body=add("merlin");
  body.explode(.812*z,.78,.79,.086,.207,.19,.42,1);
  race(T(0,.106+.14*z,0)*Y(14),.244+.079*z,z*1.39);
  race(T(0,-.56-.49*z,0)*X(180),.354+.052*z,z*.89);
  camera(P{-.14+.14*a,.43+.19*z-.25*drift-.57*c,0},
     expmix(.81,2.69,a)*(1-.11*drift-.37*c-.35*e),-68+47*a+22*drift+15*c,
     18-31*a+9*drift-64*c-19*e,-43+78*a-6*drift-29*c-21*e,2.12,.258*z,-.009,6,-.23);
  print(.96,.59-.96*a+.05*e,.19,.17);
  l.info.y=1.03+.52*drift+.6*c;
  l.fx.w=.48+.24*ramp(0,84,f)+.28*a;
  type("MERLIN 1C","梅林 1C  ·  一级发动机","01","猎鹰 1 号   /   液氧与煤油");break;}
 case 14:{
  studio(1);add("one");l.punch.w=.538;
  float a=stop(15,15),c=stop(20,10);
  camera(P{0,12.2-1.55*a+.6*c,0},expmix(4.69,24.4,a)*(1+.046*drift-.37*c),-54+42*a+14*drift,2.3-4*drift,67-53*a-6*drift+29*c,2.98,.238,.059);
  l.design={1,ramp(0,.28,u),1-sm(.22,.34,u),0};
  type("FALCON 1","猎鹰 1 号","21.3 m","2008   /   第四次发射首次入轨");break;}
 case 20:{
  studio(1);
  float a=attack(20,8),c=stop(27,6),e=stop(28,8);
  float z=a*(1-c);
  auto& motor=add("kestrel");
  motor.explode(.87*z,.96,1.15,.094,.15,0,.51,1);
  race(T(0,-.022-.035*z,0),.162+.054*z,z*1.17);
  race(T(0,.41+.41*z,0),.184+.16*z,.68*z);
  race(T(0,-.71-.49*z,0)*X(180),.36+.033*z,z*.77);
  camera(P{0,.19-.22*a+.094*drift-.63*c,0},expmix(.85,2.17,a)*(1+.073*drift-.44*c-.39*e),
   72-36*a-23*drift,7+7*a-19*drift-67*c-18*e,-11-53*a-8*drift+52*c+20*e,2.54,-.314*z,-.046,5,-.103);
  print(.95,.91-1.19*a,-.17,.18);
  type("KESTREL","红隼  ·  二级发动机","05","猎鹰 1 号共发射 5 次",1);break;}
 case 30:case 34:{
  bool v=id==34;studio(v?0:1);
  auto& e=add(v?"octa":"box");
  float a=stop(id+1,14),c=stop(id+4,7);
  const auto &parts=hubs.at(v?"falcon-9":"falcon-9-v1-0");
  for(int k=1;k<=9;k++){
   auto hub=parts[k-1];
   float q=1-ramp(cut.start-4+float(k%3)*4,beatF.at(id+1)-8+float(k%3)*4,f);
   e.poses[k]=T(hub.x*q*.72,-q*(1.1+sin(k*7.92)),hub.z*q*.72);
  }
  camera(P{0,.28,0},(v?4.68:4.21)*(1.08-.08*a-.045*drift-.167*c),0,-90+24*(1-a),38*(1-a)-5*c,3.32,.267,.048);
  type(v?"OCTAWEB":"FALCON 9",v?"猎鹰 9 号  ·  Block 5":"猎鹰 9 号  ·  v1.0",v?"1 + 8":"3 × 3",v?"梅林 1D   /   环形排布":"梅林 1C   /   方形排布");break;}
 case 38:{
  studio(5);add("nine");
  float a=stop(39,14),c=stop(42,8);
  camera(P{0,14+21*a,0},expmix(8.8,80.45,a)*(1+.043*drift-.42*c),76-51*a-13*drift,
   -6+4*a+drift,72-59*a-7*drift+29*c,3.11,-.194,.061);
  type("BLOCK 5","猎鹰 9 号","70 m","标准整流罩构型",1);break;}
 case 42:{
  studio(1);auto& o=add("nine");
  float q=attack(42,22);
  for(int i=1;i<4;i++)o.poses[i]=T(0,8.6*q,0);
  camera(P{0,44.21+2.78*q,0},9.14+5.4*q-6*stop(44,8),31-52*drift,-13+8*drift,45+26*drift,2.68);
  type("STAGE 02","二级分离","","",3);break;}
 case 44:{
  studio(0);auto& body=add("nine");float q=stop(45,13),e=stop(50,8);
  falcon(body,0,I,0,.09+.78*q+.13*drift);
  camera(P{1.86+.248*q,40.94,1.86+.28*q},expmix(1.31,2.72,q)*(1.02+.13*drift-.53*e),
    103-35*q-17*drift,19+37*q+11*drift,45-23*q-13*drift-27*e,2.46,-.18,.03,9,-.12);
  type("GRID FINS","栅格翼","04","再入时调整方向",1);break;}
 #include "heavy-close.h"
 #include "orbital-close.h"
 #include "starship-close.h"
 case 229:{
  // Four independently scaled banks, directly viewed from beneath. Each
  // settles on one of four consecutive drum pulses before the last riff.
  studio();
  const char* model[]={"merlin","octa","twentyseven","rbank"};
  const float size[]={1.564,3.7,12.2,9.8184};
  const float target[]={157,202,271,229};
  float leave=ramp(cut.end-24,cut.end+2,f);
  const float late=.5f+.5f*cosf(3.14159f*u);
  for(int n=0;n<4;n++){
   float cue=musicF.at(215+n);
   float seat=ramp(cue-32,cue,f);
   if(n&&seat<.0001f)continue;
   float tight=bell(f-cue,6.2f);
   float d=target[n]/(72*size[n])*(.035+.965*seat+.031*tight);
   float theta=(n%2?1:-1)*(51*(1-seat)+(n==2?1.9:8)*(late-.4)+26*leave);
   float x=(n-1.5f)*308.f/72.f;
   M location=T(x,(1-seat)*6.f,(1-seat)*1.15f)*X(31*(1-seat)-2*late)*Y(theta)*S(d,d,d);
   add(model[n],location);
  }
  camera(P{0,0,0},10*(1-.28*leave),0,-90,11*leave,17,0,.095);
  l.info.y=1.34+.52*drift;
  type("ENGINES","一级发动机排布");break;}

 default:return false;
 }
 return true;
}
