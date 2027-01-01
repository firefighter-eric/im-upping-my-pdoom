 case 50:case 54:case 82:case 86:{
  auto& o=add("nine");float q=id==50?lockTo(52,25):id==54?lockTo(58,32):id==86?lockTo(87,15):0.f;
  falcon(o,0,I,q,1);hideTop(o);
  if(id==86)camera(P{1.47,3.53,1.47},2.6-1.17*s,91-57*s,18-37*s,17,2.56);
  else if(id==50&&A)camera(P{1.53,3.54,1.53},1.89-.93*s,81-52*s,22-35*s,15,2.2);
  else if(id==50)camera(P{0,2.1,0},14.5+3*s,0,-90,52*s,2.7);
  else {camera(P{0,.26,0},4.56+1.78*s,37+58*s,-56+37*s,21,2.37);jetsAt(I,"single",11,1,0,.49);}
  break;}
 case 88:{
  float v=lockTo(89,17),h=1.61+4.7*sqf(1-v);
  M tr=T(0,h,0);l.info.z=3;
  auto& obj=add("heavy");for(auto &m:obj.poses)m=T(0,-5000,0)*S(0,0,0);
  falcon(obj,1,tr*T(4.25,0,0),1,1);jetsAt(tr,"single",h,1-lockTo(89,7),0,.55);
  camera(P{4.17f+1.04f*s,2.4,4.17f+1.04f*s},10.82-4.8*s,98-41*s,9+8*s,-18+18*v,2.31);
  l.fx.x=.24+.19*s;l.stage.w=888;
  break;}
