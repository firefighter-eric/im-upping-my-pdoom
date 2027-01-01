 case 176:detailCam("latch",1.96,31).explode(.74*s,.61,.29,.24,.41);print(1,1.7,0,.36);break;
 case 180:detailCam("plugs",2.23,-8).explode(.76*s,.88,.32,.29,.25);print(.991,1.7,0,.31);break;
 case 186:add("sbay");camera(P{0,.21,0},10.15-1.31*s,0,-83+34*s,43*s,2.64);print(.99,1.7,0,.219);break;
 case 190:add("boost");camera(P{0,66.31,0},12.94+6.7*s,142-151*s,-27+71*s,14-21*s,2.24);break;
 case 198:case 222:{
  if(A&&id==222){add("shoe");camera(P{.14,-.19,.06},1.27,44+89*s,23-46*s,22,2.44);}
  else if(A){add("rail");camera(P{0,.02,4.87},1.75+1.16*s,52+71*s,15-45*s,29,2.38);print(1,1.7,0,.28);}
  else{M root=I;auto& arms=add("arms");for(int i:{1,-1})arms.poses[i==1?6:7]=root*pivot(P{7.94*i,0,-11.40},Y(i*(1-s)*22));
    camera(P{0,15.64,0},30.15-11.3*s,12-22*s,64-46*s,37-26*s,2.21);}
  break;}
 case 204:detailCam("hatch",7.43,8).explode(.73*(1-s),.74,.51,.39);print(.997,1.7,0,.19);break;
 case 206:add("pez");add("mag",T(0,1.86,0));camera(P{0,5.12,0},13.21-2.54*s,23-61*s,22-36*s,-31+44*s,2.72);break;
 case 208:detailCam("sat",4.12,31).explode(.31*(1-s),.64,.066,.44,.11);break;
 case 227:add("shoe");camera(P{.14,-.19,.06},1.36,44+92*s,23-42*s,23,2.4);break;
 case 230:if(A){add("merlin");camera(P{0,-.97,0},2.47,0,-62-28*s,41*s,2.51,0,.19);print(.986,1.7,0,.42);}
  else{add("rbank");camera(P{0,.19,0},13.1,0,-72-18*s,34*s,2.6,0,.13);}break;
