 case 103:{
  studio();
  float a=stop(104,16),m=lockTo(110,11,1),end=stop(111,9);
  float e=a*(1-m);
  auto& o=add("dock");
  o.explode(.91*e,3.24,.12,.047,.093,0,.49,1);
  race(T(0,.19+.12*e,0),.664+.076*e,e*.86);
  race(T(0,-.32-.11*e,0)*X(180),.753+.111*e,e*.54);
  camera(P{0,.22-.18*a+.07*drift,.33-.33*a},
    expmix(1.39,3.51,a)*(1-.12*drift-.18*m-.42*end),
    51-73*a+27*drift,74-51*a+8*drift+49*m+8*end,61-19*a-13*drift-35*m-35*end,2.86,.242*e,.011,4.7,-.36);
  print(.928,.71-1.02*a,-.27,.236);
  type("DOCKING","对接环与锁紧机构","","");break;}
 case 111:{
  studio(1);auto& o=add("nine");float q=stop(112,16);
  o.poses[2]=T(8.65*q,3*q,0);o.poses[3]=T(-8.65*q,3*q,0);
  camera(P{0,62+3*q,0},expmix(6.47,17.62,q),48-73*q,-27+41*q,-31+56*q,2.44);break;}
 case 114:{
  studio();
  float a=attack(114,7),m=lockTo(120,6,2),c=stop(121,8);
  float e=a*(1-m);
  auto& o=add("panel",Y(180));
  o.explode(.92*e,.69,.013,.007,.16,0,.91,7);
  add("bus",Y(180));
  camera(P{-7.9-1.87*a-.61*drift+8.87*c,1.49-1.92*a+.84*drift,.178+.34*e},
   expmix(3.49,2.45,a)*(1+.13*drift+.24*m+6.63*c),-17-32*a+6*drift+21*m+19*c,33-24*a-8*drift,-36+9*a+11*drift+38*c,2.28,0,0,7,0);
  l.info.y=3.11+.32*drift;l.design.w=1;
  type("STARLINK","星链 V2 Mini  ·  太阳电池阵列","","",3);break;}
 case 121:{
  studio(2);float q=stop(122,16);
  for(int i=-2;i<=2;i++){
   M tr=T(i*17*(.32+q),i*6*(.25+q),-fabs(i)*(15+12*drift))*Z(25-i*4);
   add("link",tr*Y(180));
  }
  camera(P{0,2.6,0},expmix(9.5,37,q)*(1+.12*drift-.47*stop(124,7)),-35+31*q+16*drift,25-26*q,-31+37*q+11*drift,2.18,0,.04);
  break;}
