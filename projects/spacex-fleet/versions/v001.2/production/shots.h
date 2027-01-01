// Metres, +Y up. Camera heights are vertical spans at the focal plane.
// The driver selects the cut before temporal jitter so exposure never dissolves a cut.
void Shot::family(float d){
 add("one",T(-68,-24*d,0));add("nine",T(-27,-48*d,0));
 add("heavy",T(15,-68*d,0));stack(T(65,-84*d,0));
}
void Shot::scene(){
 int id=cut.beat;
 float f=frame+(t*30-frame),a=progress,b=speed;
 // Land exactly on a measured beat, regardless of the neighbouring shot lengths.
 auto land=[&](int i,float duration=14.f){float end=beatF.at(i);return ramp(end-duration,end,f);};

 auto mode=[&](float mood){l.info.z=mood;};
 auto studio=[&](float h,float mid,float angle,float lean,float dx=.26f){
  camera(P{0,mid,0},h,angle,-5+7*a,lean,2.8,dx);
 };
 auto noon=[&](float g,float mist){mode(3);l.fx.x=g;l.fx.y=mist;};

 float m=.64*u+.36*ramp(.68,1.,u);
 float pan=.4*u+.6*ease(u);
 float w=.16f*u+.60f*ramp(-.08,.24,u)+.24f*ramp(.72,1.04,u);
 l.info.y=.19*t+.52*b+.32*a;
 switch(id){
  case 14:{
   add("one");mode(1);float s=land(16,34);
   camera(P{0,12.2-1.5*s,0},expmix(5,22.5,s)*(1+.05*u),-42+79*a,-4+6*m,66-46*s-6*u,2.5,.28);
   label={"FALCON 1","猎鹰 1 号","21.3 m","2008  /  第四次发射首次入轨",0};break;}
  case 24:{
   Object& obj=add("one");float s=land(25,14),d=land(26);
   obj.poses[1]=T(0,3*s,0);
   obj.poses[2]=T(1.52*d,3*s+1.9*d,0);
   obj.poses[3]=T(-1.52*d,3*s+1.9*d,0);mode(1);
   camera(P{0,15+1.62*s,0},10+9*d,-12+21*pan,3,67+11*u,3.4,0,0);
   label={"KESTREL","二级发动机","","",3};break;}
  case 28:{
   add("one");float r=land(29);camera(P{0,-.75,0},3+8*r,36+22*m,-23+12*m,25+29*m,2.18);
   jetsAt(I,"single",8,1,0,.44);break;}
  case 38:{
   add("nine");mode(5);float q=land(40,32);
   studio(expmix(9,55,q)+3*u,15+20*q,140-183*a,70-16*q,-.16);
   label={"BLOCK 5","猎鹰 9 号","70 m","标准整流罩构型",1};break;}
  case 42:{
   mode(1);Object& obj=add("nine");float r=land(44,23);
   for(int i=1;i<4;i++)obj.poses[i]=T(0,r*7.8,0);
   camera(P{0,45+r*3,0},11+3*a,25-57*m,-16+12*a,58+8*m,2.5,0,0,5,-.6);
   label={"STAGE 02","二级分离","","",3};break;}
  case 46:{
   Object& obj=add("nine");float r=land(48,23);falcon(obj,0,I,0,r);
   camera(P{1.74+.42*r,40.45f,1.74+.42*r},2.85+2.9*m,100-67*a,14+31*b,21-40*a,2.13,-.15,0,8,-.37);
   label={"GRID FINS","栅格翼","04","再入时调整方向",1};break;}
  case 50:{
   auto &o=add("nine");float r=land(52,25);falcon(o,0,I,r,1);
   mode(1);camera(P{0,5-2*r,0},6+11.8*r,-15+46*a,-26+30*r,-21+28*r,2.4,.21);
   label={"LANDING","着陆腿","04","展开锁定",0};break;}
  case 54:{
   auto& o=add("nine");falcon(o,0,I,land(58,32),1);hideTop(o);mode(3);
   camera(P{0,11+10*m,0},expmix(26,65,land(56,29)),15-32*m,-25+20*m,18-17*a,2.2,.27);
   jetsAt(I,"single",18-5*a,1,0,.52);
   label={"RETURN","一级返回  /  Block 5","10 ×","2021  /  单枚一级十飞十落",0};break;}
  case 59:{
   float r=land(60,16),y=1.566+6.4*sqf(1-r);M tr=T(0,y,0);
   Object& obj=add("nine",tr);falcon(obj,0,tr,1,1);hideTop(obj);
   camera(P{0,4,0},11+5*m,3+21*m,-2,0,2.5,0,0);
   jetsAt(tr,"single",y,1-land(60,6),0,.51);
   noon(3.63/(11+5*m),.89*r*(1-.44*m));break;}
  case 78:{
   Object& obj=add("heavy");mode(2);
   float r=land(81,42)*.55+u*.45;
   for(int i:{1,2}){float sign=i==1?-1:1;
    M pose=T(sign*r*15,-26*r,0)*pivot(P{sign*4.25f,23,0},Z(-sign*r*14));
    falcon(obj,i,pose,0,0);
   }
   camera(P{0,27-18*r,0},46+33*r,34-41*a,-13+22*m,35-54*a,2.7);
   jetsAt(I,"falcon-9",39,.77,0,.51);
   label={"SEPARATION","侧助推器分离","","",3};break;}
  case 82:case 88:{
   bool down=id==88;auto& o=add("heavy");
   for(int i=0;i<32;i++)o.poses[i]=T(0,-5000,0)*S(0,0,0);
   float r=down?land(89,17):land(87,42);
   float h=1.61+(down?4.7*sqf(1-r):14.7+18*sqf(1-u));
   for(int i:{1,2}){
    float side=i==1?-1:1;M tr=T(side*16,h,0);
    falcon(o,i,tr*T(-side*4.25,0,0),down?1:r,1);
    jetsAt(tr,"single",min(h,21.f),down?1-land(89,7):1,0,.55);
   }
   if(down){
    float zoom=land(90,29),mid=14+9.5*zoom;
    camera(P{0,mid,0},41+20*zoom+2*m,-8+13*m,1,0,3.8,.12);
    noon((mid-1)/l.eye.w,.72*r*(1-.46*m));
   }
   else{camera(P{0,32+8*(1-u),0},78-10*m,-22+26*a,-7+7*a,-5+5*a,3);noon(.477,.33*a);}
   label={"TWIN LANDING","两枚侧助推器同步着陆","","",3};break;}
  case 94:{
   add("cargo");mode(2);float q=land(96,30);
   camera(P{0,3,0},expmix(4.7,12.9,q),-47+76*a,61-43*q,36-56*a,2.5,-.094,.13);
   label={"DRAGON","2012   /   一代货运龙首次抵达空间站","","",3};break;}
  case 100:{
   mode(1);Object& o=add("crew");float gap=land(103,27)*1.85;
   o.poses[5]=T(0,-gap,0);
   camera(P{0,4.75-1.69*m,0},expmix(5,13,land(102,30)),108-126*a,34-27*m,25-40*a,2.65,.26);
   label={"CREW DRAGON","载人龙飞船","2020","首次载人  /  Demo-2",0};break;}
  case 106:{
   auto& o=add("crew");float q=land(108,28);o.poses[4]=pivot(P{0,6.935,-1.135},X(-118*q));
   camera(P{0,7.13,0},5.9-2.44*a,58-49*m,19+55*q,28-36*m,2.7,-.22,0,7,-.51);
   label={"DOCKING","对接机构","","",1};break;}
  case 110:{
   mode(5);auto& o=add("nine");float r=land(112,28)*.75+.25*u;
   o.poses[2]=T(7*r,3*r,0);o.poses[3]=T(-7*r,3*r,0);
   camera(P{0,62+3*r,0},14+4*r,20-29*m,-14+22*m,-18+35*a,2.47);
   label={"FAIRING","整流罩分离","","",3};break;}
  case 118:{
   mode(2);float q=land(120,31);
   for(int i=-2;i<=2;i++){
    M tr=T(i*14*(.55+q),i*5*(.25+q),-fabs(i)*(15+12*a))*Z(22-5*i);
    add("link",tr*Y(180));
   }
   camera(P{0,2.6,0},expmix(10,37,q),-38+26*m,3+13*m,-14+23*a,1.85,0,.19);
   label={"STARLINK","星链   /   V2 Mini","","",3};break;}
  case 124:{
   add("hop");camera(P{0,7+3*m,4.55},3+1.5*b,-30+60*a,-14,45-62*a,2,0,0,9);break;}
  case 126:{
   mode(1);add("hop");float r=land(129,35);
   camera(P{0,9,0},expmix(11,26,land(128,31)),16+127*a,-7+21*m,-11+11*r,2.48,.24);
   label={"STARHOPPER","星虫试验箭","150 m","2019  /  低空跳跃",0};break;}
  case 132:{
   mode(3);add("sn",pivot(P{0,25,0},Z(78+9*m)));
   camera(P{0,25,0},38-7*u,-25+49*pan,-29+46*pan,-12+16*a,1.93,0,-.062);
   label={"SN15","星舰原型   /   腹部迎风减速","","",3};break;}
  case 137:{
   float r=land(140,37),h=9*(1-r)+2.65*(1-land(141,19));M tr=T(0,h,0)*pivot(P{0,25,0},Z(87*(1-r)));
   auto& o=add("sn",tr);
   for(int k=0;k<6;k++){M m=Y(k*60);o.poses[20+k]=tr*m*pivot(P{0,1.41,3.72},X(180*(1-land(140,21))))*Y(-k*60);}
   camera(P{0,25,0},65+2*m,-24+26*a,1,0,3,.18);
   jetsAt(tr,"sn",max(1.01f,21*(1-r)+h+.94f),.96*(1-land(141,8)),.86,.58);noon(24/l.eye.w,.66*r);
   label={"FLIP","翻身点火","2021","SN15  /  高空试飞着陆",0};break;}
  case 142:{
   add("ship");float q=land(144,25);
   camera(P{0,17+19*(.38*u+.62*q),-4.15},7+3*m,149+58*a,17-32*m,48-29*a,2,0,0,9);
   l.info.y+=1.15*pan;break;}
  case 146:{
   add("ship");camera(P{-.8+2*pan,40+3.3*m,4.13},expmix(1.63,7,w),-34+65*m,22-21*b,-29+42*m,2.37,-.16,0,21);
   label={"HEAT SHIELD","六边形隔热瓦","","",1};break;}
  case 150:{
   mode(1);stack(I);float q=land(153,41);
   camera(P{0,89-26*q,0},expmix(29,138,q),-128+97*pan,8-16*m,61-54*q,2.7,.25);
   label={"STARSHIP","星舰  /  超级重型","~124 m","两级组合高度",0};break;}
  case 174:{
   float q=land(175,18);
   add("boost");camera(P{0,-1.6*m,0},12+18*m,6+15*m,-53+46*q,10+27*land(176,29),2.65,.1,.10);
   jetsAt(I,"super-heavy-b23",19+17*a,(.53+.12*hit)*(.37+.63*sm(0,.085,u)),.94,.55);break;}
  case 178:{
   mode(6);float h=42*(.21*u+.79*u*u);stack(T(0,h,0));add("tower",T(0,-14.6,-34.5));
   M at=T(0,92.377,-12.05);auto& arms=add("arms",at);
   for(int i:{1,-1})arms.poses[i==1?6:7]=at*pivot(P{7.94*i,0,-11.40},Y(i*32));
   camera(P{0,24+24*u,0},62+63*m,38-1*m,-14,9-9*a,1.78,.14);
   jetsAt(T(0,h,0),"super-heavy-b23",53,.83,.72,.59);l.fx.y=1.-.57*u;l.design={3,u,0,0};break;}
  case 182:{
   mode(3);stack(I);
   camera(P{0,50,0},102+56*m,-32+49*a,-29+17*m,54-19*a,1.91);
   jetsAt(I,"super-heavy-b23",71,.88,.71,.61);l.fx.y=.48*(1-a);
   label={"LIFTOFF","第 16 飞   /   B23 + S43","","",3};break;}
  case 186:{
   mode(2);float q=land(188,18);
   stack(I,26*sqf(u)*q);
   camera(P{0,73+12*u,0},27+52*a,-17+48*m,-11+2*a,66+6*u,2.42);
   if(q>.01)jetsAt(T(0,72.3+26*sqf(u)*q,0),"six",5+27*sqf(u),q,.96,.67);
   label={"HOT STAGING","热分级  /  飞船 6 台猛禽","","",3};break;}
  case 190:{
   mode(2);float q=land(193,40);M tr=T(-33*m,-28*m,0)*pivot(P{0,36,0},Z(147*q));
   add("boost",tr);M ship=T(12*u,98+58*u,0);add("ship",ship);
   camera(P{0,68,0},118+30*m,6-17*m,11-14*a,54+13*u,2.5);
   jetsAt(ship,"six",47,.81,.9,.62);break;}
  case 194:{
   mode(6);add("boost");
   camera(P{0,12,0},29+56*m,160-54*a,-35+26*a,21-19*a,1.96,-.18);
   jetsAt(I,"triple",39-9*m,1,.84,.73);label={"BOOSTBACK","超级重型  /  返回星基地","","",3};break;}
  case 198:case 222:case 227:{
   bool ship=id!=198;float rail=ship?131.2:126.5,off=ship?38.677:64.639;
   float r=id==227?1:ship?land(227,78):land(202,64);
   float compression=id==227?u:ship?0:sat((f-beatF.at(202))/40);
   rail-=.58*expf(-5*compression)*sinf(11*compression);
   float v=rail-off+43*(1-r);
   M tr=T(0,v,0);add(ship?"ship":"boost",tr);
   add("tower",T(0,0,-34.5));
   M at=T(0,rail-18.60,-12.05);auto& arms=add("arms",at);
   float open=(1-sm(.36,.96,r))*22;
   for(int i:{1,-1})arms.poses[i==1?6:7]=at*pivot(P{7.94*i,0,-11.40},Y(i*open));
   mode(ship?3:6);
   if(id==227){
    camera(P{4.71,131.6,0},4.2+3.6*a,54+38*m,15-12*m,-13+13*a,2.06,0,0,11);
    break;
   }
   camera(P{0,rail-13+27*(1-r),-9},ship?96-21*m:131-39*m,39+17*pan,3-8*m,0,2.7,.15);
   if(r<.998)jetsAt(tr,ship?"ship":"triple",36-24*r,(1-r*.34)*(1-sm(.88,1,r)),.77,.63);
   l.fx.y=.37*r;
   label={ship?"S43":"B23",ship?"次日  /  飞船回塔":"第 16 飞  /  助推器回塔",ship?"02":"01",ship?"第二次捕获":"第一次捕获",0};break;}
  case 204:{
   mode(2);M tr=pivot(P{0,26,0},Y(-68+122*a)*Z(78));add("ship",tr);
   camera(P{0,26,0},46-10*m,-24+40*m,8,4+11*m,2.52,0,.18);
   label={"IN ORBIT","在轨投放 24 颗星链 V3","","",3};break;}
  case 210:{
   mode(4);add("ship",pivot(P{0,26,0},Z(82)));
   camera(P{0,26,0},19+20*m,28-33*m,-29+23*m,28-14*m,2);
   l.info.w=.74+power;label={"REENTRY","再入大气层","","",3};break;}
  case 214:{
   mode(3);add("ship",pivot(P{0,26,0},Z(82)));
   camera(P{0,26,0},43-9*b,-29+56*m,46-52*m,28-26*a,1.78);break;}
  case 218:{
   mode(3);float r=land(221,38);M tr=pivot(P{0,26,0},Z(82*(1-r)));add("ship",tr);
   camera(P{0,19,0},63+8*m,-26+31*m,-6,9-9*u,2.4);
   jetsAt(tr,"ship",35-16*r,1,.81,.73);break;}
  case 230:{
   mode(1);family(0);camera(P{0,58,0},expmix(202,173,land(232,32)),12-12*land(233,44),0,0,9,0,.026);
   l.fx.x=-.026*.5+58/l.eye.w;break;}
  default:camera(P{0,0,0},4,0,0);break;
 }
}
