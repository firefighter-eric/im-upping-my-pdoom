 case 1:detailCam("pump",.84,-5,.32);print(1,1.7,0,.4);break;
 case 4:if(A)detailCam("pump",.54,6,.38);else detailCam("merlin",2.8,-34);break;
 case 14:case 24:{
  bool lower=id==14?A:!A;auto& e=detailCam(lower?"merlin":"kestrel",lower?2.39:1.55,lower?-44:12);
  if(A) {e.explode(.6*(1-s),.77,.72,.085,.25,0,.6,1);print(1,1.7,0,.35);}break;}
 case 38:add("nine");camera(P{0,63,0},8.45-4*s,29+111*s,34-65*s,12+41*s,2.3);break;
 case 40:if(A){add("octa");camera(P{0,1.2,0},5.3-1.22*s,27-48*s,-24-58*s,11-8*s,2.7);print(1,1.7,0,.15);}
  else {auto& g=add("nine");falcon(g,0,I,0,lockTo(41,17,2));camera(P{1.74,41.1,1.74},5.33-1.6*s,104-65*s,32+23*s,18-26*s,2.54);}break;
 case 42:if(A){detailCam("mvac",4.8).explode(.93*(1-s),.8,.65,.16,.19,0,.4,1);print(1,1.7,0,.29);}else{add("mvac");camera(P{0,-1.45,0},3.19-1.29*s,13,-62-26*s,55*s,2.3);}break;
 case 46:if(A){detailCam("fin",1.56,-23).explode(.61*(1-s),1.01,.44,.048);print(1,1.7,0,.52);}
  else {auto& o=add("nine");falcon(o,0,I,0,lockTo(48,25));camera(P{1.398,40.98,1.4},.83+.31*s,88-54*s,9+34*s,17,2.57);}break;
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
 case 78:add("heavy");camera(P{-4.25,41,0},5.26+4*s,-36+82*s,12-24*s,-49+34*s,2.45);break;
