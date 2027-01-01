 case 65:{
  // The three cores remain identifiable while each engine travels down
  // its own axis. The camera skims the front row during the eight-beat bar.
  studio();
  float a=stop(66,14),join=lockTo(72,10,2),turn=stop(73,12);
  float e=a*(1-join);
  auto& bank=add("twentyseven");
  for(int n=1;n<=27;n++){
   int side=(n-1)/9;
   float x=side==0?0:side==1?-4.25:4.25;
   P hub=hubs.at("falcon-9")[(n-1)%9];
   float offset=.73+.39*hub.z+.17*cos(3*n);
   bank.poses[n]=T((hub.x*.51+x*.13)*e,-e*(offset*1.61+1.48),hub.z*.66*e);
  }
  bank.explode(.79*e,1.08,.081,.071,.098,.87,.44,8);
  camera(P{-.35+.82*drift-.47*turn,1.48-2.22*a+1.29*join,1.17*(1-turn)},
    expmix(2.68,5.49,a)*(1.09+.094*drift+.07*turn),(-49+30*a+12*drift)*(1-turn),
    3-21*a+3*drift-75*turn,51-31*a-4*drift-16*turn,2.41,0,.044,6,-1.26);
  l.info.y=.91+.27*drift;
  print(.95,1.14-1.47*a,.27,.12);
  type("MERLIN 1D","重型猎鹰  ·  三组九机并联","","",3);break;}
 case 73:{
  studio();add("heavy");
  // Three unvoiced metallic accents in the break, then the first full
  // bass transient in bar 78. These are lighting cues, not an ignition order.
  float left=lockTo(74,6,2),middle=lockTo(75,6,2),right=lockTo(76,6,2);
  float close=lockTo(77,9,2),go=stop(78,6);
  camera(P{0,.055,0},8.23-.32*drift-1.12*close-2.57*go,0,-90+4*close+26*go,13*go,3.43,0,.011+.035*go);
  l.punch.x=left;l.punch.y=middle;l.stage.z=right;
  l.info.w=.034*(left+middle+right)+.19*close+.21*go;
  l.info.y=1.12+.41*drift;
  type("27","一级发动机","","",3);break;}
 case 78:{
  studio();add("heavy");
  float r=attack(78,9),q=stop(79,11),w=stop(80,8);
  l.info.y=1.63+.74*drift;
  camera(P{0,-.84-3*drift,0},expmix(5.51,17.89,.43*r+.57*q)*(1+.28*drift-.22*w),-3+19*drift,
     -57+37*r+17*q,13+16*drift-17*w,2.84,0,.06+.24*r);
  jetsAt(I,"falcon-heavy",11+31*r,.78+.17*r,.035,.47);
  break;}
 case 80:{
  studio(2);auto& o=add("heavy");float r=.61*stop(81,18)+.39*drift;
  for(int n:{1,2}){
   float sign=n==1?-1:1;
   M tr=T(sign*14*r,-21*r,0)*pivot(P{4.25*sign,26,0},Z(-sign*11*r));
   falcon(o,n,tr,0,0);
  }
  camera(P{0,20-7*r,0},expmix(31,69,r),36-34*r,-24+27*r,48-72*drift,2.53);
  jetsAt(I,"falcon-9",41,.72,0,.54);
  type("SEPARATION","侧助推器分离","","",3);break;}
