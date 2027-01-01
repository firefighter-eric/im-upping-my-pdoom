 case 142:{
  studio();
  float a=attack(142,8),r=lockTo(149,8,1),end=stop(150,9);
  auto& o=add("ceramic");
  float e=a*(1-r);
  o.explode(.964*e,0,1.21,.016,.31,0,.56,6);
  camera(P{-.41+.27*drift,4.64-.31*drift,3.51+1.12*e},
    expmix(.96,3.03,a)*(1.04+.058*drift+.68*r-.54*end),
    -19-17*a+5*drift+31*r,24+5*a-6*drift-20*r,57-25*a-3*drift+28*end,
    2.32,0,0,9,.07);
  l.info.y=1.8+.64*drift;
  type("HEAT SHIELD","星舰  ·  六边形隔热瓦","","",3);break;}
 case 154:{
  studio();float r=lockTo(161,8,1),go=stop(162,9);
  float a=attack(154,14);
  for(int n=0;n<3;n++){
   float delay=abs(n-1)*8;
   float settle=ramp(cut.start-10+delay,cut.start+20+delay,f);
   float e=(1-r)*(.44+.56*settle);
   // Equal scale. The engine bells have a common exit plane in the
   // assembled view. The three exhibits retain their actual model heights.
   float h=n==0?1.4923:n==1?1.403:1.327;
   float y=h-1.29;
   auto& motor=add(n==0?"r1":n==1?"r2":"r3",
    T((n-1)*2.28,y+(n==1?-1:1)*1.85*(1-settle),0)*Y(44+24*drift+51*(1-settle)));
   motor.explode(e*.755,.24,.62,.161,.19,-.54,.58,9);
  }
  camera(P{0,.42-.18*r-.57*go,0},expmix(2.74,4.97,a)*(1+.018*drift-.121*r-.51*go),
    -17+14*a+6*drift,4-6*drift-49*go,18-18*a-17*go,4.7,0,.144);
  l.info.y=2.84+.52*drift;
  l.punch.x=bell(f-beatF.at(155),17.4);
  l.punch.y=bell(f-beatF.at(157),17.4);
  l.stage.z=bell(f-beatF.at(159),17.4);
  print(.96,.962-1.22*a,-.113,.204);
  type("RAPTOR","三代猛禽");break;}
 case 162:case 163:case 164:case 165:{
  studio();
  int n=id-162;
  const char *names[]={"merlin","box","octa","twentyseven"};
  const float height[]={2.39,4.54,5.05,10.65};
  float a=ramp(cut.start-2,cut.start+4,f),b=ramp(cut.end-4,cut.end+4,f);
  auto& o=add(names[n]);float e=1-a;
  o.explode(e*.92,.81,.294,.064*height[n],.11,n==0?0:1,.28,n==0?1:4);
  camera(P{0,n==0?-.51f:.54f,0},height[n]*(1+.39*e-.26*b),0,-90+22*e,28*e-12*b,2.65,.237);
  type("ARRAY","一级发动机");
  break;}
 case 166:{
  studio();
  // The three rings draw in on separate subdivisions. Before that,
  // leave about 2.6 s of inspection at a slight grazing angle.
  auto& bank=add("rbank");
  float open=attack(166,10),inner=lockTo(173,7,0),middle=lockTo(173,6,1),outer=lockTo(173,6,2);
  float face=stop(174,13);
  // Send the empty thrust shield backwards so its sockets do not
  // double the count during the radial inspection.
  float separate=open*(1-outer),diam=1-.998*separate;
  bank.poses[0]=T(0,9.1*separate,0)*S(diam,diam,diam);
  for(int k=1;k<=33;k++){
   P h=hubs.at("super-heavy-b23")[k-1];
   float q=open*(1-(k<=20?outer:k<=30?middle:inner));
   float drop=k<=20?3.84:k<=30?3.06:2.28;
   float radius=k<=20?.612:k<=30?.54:.55;
   bank.poses[k]=T(h.x*q*radius,-q*drop,h.z*q*radius);
  }
  bank.explode(.64*open*(1-inner),.34,.027,.071,.106,1.34,.41,8);
  camera(P{0,.61-2.81*open+2.81*face,0},
     expmix(11.99,19.18,open)*(1-.062*drift-.20*face-.173*inner*(1-outer)),
     -25+15*open+19*drift,-90+19*open-13*drift-6*face+6.1*inner*(1-face),
     21*open-17*drift-4*face+21*(inner-outer),2.86,.256-.19*face,.074);
  l.info.y=.83+.39*drift;
  type("RAPTOR 3","超级重型  ·  猛禽 3","33","外环 20   /   中环 10   /   中心 3");break;}
 case 186:{
  studio(2);
  // The rocket clock runs at a crawl while the camera goes on moving.
  float a=stop(187,9),out=lockTo(193,9,2),turn=stop(194,6);
  float g=7.36*a+2.82*drift+31.28*out;
  l.info.x=cut.start/float(fps)+.37*a+.118*drift+.74*out;
  l.info.y=.83+.24*drift+.27*turn;
  l.stage.x=-.12+1.25*(.17*a+.15*drift+.68*out);
  l.stage.y=.12+.12*drift+.45*out;
  hit=0;power=.47;
  add("boost",T(-17*out,-21*out,0)*pivot(P{0,36,0},Z(86*turn)));
  M ship=T(7*out,72.3+g,0);
  add("ship",ship);
  jetsAt(ship,"six",4+6*a+1.76*drift+36*out,.69+.12*a,.84);
  camera(P{0,72.31+g*.49,0},expmix(13.41,22.86,a)*(1+.078*drift+4.27*out),
   -24+11*a+11*drift,-32+15*a+6*drift+24*turn,69-8*drift-14*turn,2.49,0,.02+.07*drift);
  type("HOT STAGING","热分级  ·  飞船 6 台猛禽","","",3);break;}
 case 206:{
  studio();
  // Twelve pairs, suspended between opening and the return to the
  // packed state. The layout is an illustration, not a deployment order.
  auto& payload=add("mag");float a=stop(207,13),r=stop(210,10);
  float e=a*(1-r);
  for(int i=0;i<12;i++)for(int j=0;j<2;j++){
   float side=j?1:-1;
   float turn=(i-5.5)*5*e;
   payload.poses[2*i+j+1]=Y(turn)*T(side*.23*e,(i-5.5)*.81*e,side*3.86*e)*X(7*side*e);
  }
  camera(P{0,2.61,0},expmix(5.87,20.72,a)*(1+.092*drift-.54*r),
    -33+97*a+19*drift,31-13*a+4*drift,-42+16*a+12*drift+35*r,2.53,.198*e);
  type("STARLINK","星链 V3","24","12 层   /   每层 2 颗");break;}
 case 210:{
  studio(4);
  float a=stop(211,15),end=stop(216,9);
  add("ship",pivot(P{0,26,0},Z(82)));
  l.info.w=1.63+.34*drift;l.info.x=cut.start/float(fps)+.53*a+.26*drift+.52*end;
  l.stage.y=.26+.19*drift+.49*end;
  camera(P{0,26,0},expmix(16.72,36.6,a)*(1+.057*drift-.59*end),46-27*a-18*drift,-32+25*a+7*drift,39-12*a-11*drift-22*end,1.96,0,.05);
  type("REENTRY","星舰  ·  再入大气层","","",3);break;}
 case 222:case 224:{
  studio(3);bool wide=id==222;
  float fall=stop(224,32),seat=stop(228,8);
  float v=131.20f-.186*bell(f-beatF.at(228)-4.f,6.8);
  float delta=41*(1-fall)+(.18+.21*(1-drift))*(1-seat);
  M tr=T(0,v-38.677+delta,0);
  add("ship",tr);add("tower",T(0,0,-34.5));
  M base=T(0,v-18.60,-12.05);auto &arms=add("arms",base);
  float theta=22*(1-fall)+1.38*(1-seat);
  for(int i:{1,-1})arms.poses[i==1?6:7]=base*pivot(P{7.94*i,0,-11.4},Y(i*theta));
  if(wide){
   camera(P{0,v-12+22*(1-fall),-7.11},expmix(116,68,fall),14+27*drift,14-18*drift,17-15*drift,2.62,.13);
   jetsAt(tr,"ship",36-24*fall,(1-fall*.42)*(1-sm(.82,.98,fall)),.77);
  }else{
   float end=stop(229,8);
   l.info.x=cut.start/float(fps)+.19*drift+.25*end;
   camera(P{4.97,v+.41+.37*(1-seat),0},5.74+.16*drift+5*end,
    57+10*drift,18-6*drift,-18+4*drift+12*end,2.67,-.237,0,8,-.014);
   type("S43","飞船回塔","02","第二次捕获   /   承力点落上托轨",1);
  }
  break;}
