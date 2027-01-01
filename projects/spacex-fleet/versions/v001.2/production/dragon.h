// The ring of the berthing hatch bridges both Dragons. A planar laser
// terminal in turn opens onto the orbital array. Keep the spans in metres.
case 92:{
 studio(0);float r=lockTo(93,15),s=lockTo(94,12);
 auto& o=add("cbm");o.explode(.91*(1-r),1.12,.57,.19,.38,0,.43,1);
 camera(P{0,.85,.13},expmix(4.22,1.77,r)*(1-.29*s),-41+77*arc,34+54*r,63-73*drift,2.42,0,0,5,-.3);
 print(1,1.15-1.36*sm(.02,.75,u),-.22,.2);
 window(2,936,468,251,"CBM");type("DRAGON","货运龙飞船","","",3);
 break;}
case 94:{
 float r=lockTo(96,28),q=lockTo(98,21),exit=lockTo(99,13,2);
 camera(P{0,5.37-2.61*r,0},expmix(2.6,13.8,r)*(1-.35*q-.35*exit),-53+127*drift,78-63*r+25*q,63-73*drift,2.4,-.064,.104);
 window(1,912,73,299,"BERTHING",sm(.19,.39,u)*(1-sm(.64,.85,u)));break;}
case 100:{
 float q=lockTo(102,26),r=lockTo(103,13);
 camera(P{0,5.8-1.66*q,0},expmix(3.9,10.99,q)*(1-.27*r),103-139*drift,34-47*flow,43-61*drift,2.45,.22);
 l.design={1,sm(.01,.44,u),1-sm(.34,.51,u),0};
 window(1,927,73,276,"CAPSULE");window(2,940,480,251,"DOCKING",sm(.35,.56,u));break;}
case 103:{
 studio(0);float lift=lockTo(104,14),seal=lockTo(105,16,1);
 auto& part=add("cap");
 part.explode(.76*lift*(1-seal),.66,.65,.78,.29,0,.75);
 auto& ship=add("crew");
 // Show the trunk independently, without a second capsule.
 for(int n=0;n<=5;n++)if(n!=5)ship.poses[n]=T(0,-5000,0)*S(0,0,0);
 ship.poses[5]=T(0,-5.85-2.5*lift-1.77*seal,0);
 camera(P{0,-.83,0},expmix(6.8,11.47,lift)*(1-.58*seal-.25*tail),-42+124*drift,-27+42*arc,39+33*drift,2.18,0,.01);
 print(1,-.22+1.37*sm(.04,.39,u)-1.32*sm(.58,.88,u),.15,.15);
 type("TRUNK","返回舱与非加压舱","","",3);break;}
case 106:{
 float q=lockTo(106,10,2);camera(P{0,7.1,0},expmix(5.84,3.55,q)*(1-.33*tail),71-66*drift,13+58*flow,47-63*drift,2.57,-.17,0,5,-.39);
 window(2,65,484,247,"NOSE CONE");break;}
case 108:{
 studio(0);float r=lockTo(108,10,2),end=lockTo(109,12,2);
 auto& ring=add("dock");ring.explode(1-.61*r-.39*end,3.41,.33,.128,.131,0,.54,1);
 camera(P{0,0,-.03},expmix(3.4,2.57,r)*(1-.57*tail),-13+74*drift,13+69*arc,55-82*flow,2.26,0,0,3.4);
 print(1,1.36-1.59*flow,-.28,.214);
 window(1,61,82,263,"PORT");window(2,969,505,232,"RING",sm(.13,.33,u));
 break;}
case 110:{
 float q=lockTo(111,15);l.punch.w=sm(.03,.37,u)*(1-sm(.63,.92,u));
 camera(P{0,62+4*drift,0},expmix(9.55,17,q)*(1-.37*tail),36-73*drift,-28+42*arc,-48+81*flow,2.47);break;}
case 112:{
 studio(1);float q=lockTo(113,18,2),r=lockTo(114,9);
 auto& m=add("laser");m.explode(.89*(1-q),1.06,1.22,.04,.36,0,.77,1);
 camera(P{0,.012,0},expmix(.62,.312,q)*(1-.17*r),-14+69*drift,27-43*arc,48-81*drift,2.12,0,0,8,-.063);
 print(1,1.36-1.64*sm(.04,.84,u),.28,.26);
 type("LASER LINK","星间激光链路","","",3);break;}
case 114:{
 studio(0);
 float p=lockTo(115,15),q=lockTo(116,17),r=lockTo(117,16,1);
 auto& m=add("bus",Y(180));m.explode(1-.43*p-.57*q,2.06,.37,.28,.39,0,.56,3);
 auto& panels=add("panel",T(-5*p*(1-q),-.08,.24)*Y(180));panels.explode(.53*(1-q),2.42,.18,.22,.44,0,.7,3);
 camera(P{.84-.84*p-8.68*r,1.71-1.71*p,0},expmix(1.16,7.64,.6*p+.4*q)*(1-.45*r-.31*tail),21-78*drift,42-68*arc,-29+49*drift,2.4,0,0,5,-.42);
 l.design.w=1;print(.997,1.21-1.44*sm(.04,.61,u),-.23,.104);
 window(1,61,75,254,"OPTICS");window(2,939,467,277,"BUS",sm(.19,.42,u));type("V2 MINI","星链卫星","","",3);
 break;}
case 118:{
 float q=lockTo(120,28);
 camera(P{0,2.6,0},expmix(7.3,38,q)*(1-.45*tail),-53+67*drift,21-32*flow,-46+63*drift,1.94,0,.16);
 break;}
case 121:{
 studio(0);float q=lockTo(122,16),r=lockTo(123,15,2);
 auto& m=add("panel",Y(180));
 m.explode(1-.39*q-.61*r,3.4,.47,.158,.63,0,.93,5);
 camera(P{-11.73+6.28*drift,0,.19},expmix(2.55,5.63,q)*(1-.67*tail),-64+54*drift,33-41*flow,-28+46*drift,2.28,0,0,5);
 print(.998,1.06-1.41*sm(.01,.58,u),.24,.071);
 l.design.w=1;type("ARRAY","太阳电池阵列","","",3);break;}
