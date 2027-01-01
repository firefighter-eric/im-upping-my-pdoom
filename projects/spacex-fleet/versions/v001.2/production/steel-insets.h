 case 126:if(A){detailCam("r1",3.2);print(.997,1.7,0,.22);}else{add("hop");camera(P{0,4,0},12.2,21+73*s,-26-23*s,26,2.6);}break;
 case 129:detailCam("r1",A?.956:1.75,A?4:-71,A?.56:-.81);if(A)print(1,1.7,0,.16);break;
 case 132:add("sn");camera(P{0,41,0},13.14,52+64*s,12-17*s,22+47*s,2.17);break;
 case 137:{
  auto& o=add("sn");
  for(int k=0;k<6;k++)o.poses[20+k]=Y(k*60)*pivot(P{0,1.41,3.72},X(180*(1-lockTo(140,21))))*Y(-k*60);
  camera(P{0,1.11,0},expmix(16.42,11.18,s),8+104*s,-68+53*s,47-42*s,2.31);
  jetsAt(I,"sn",17,.86*(1-lockTo(141,8)),.82,.61);break;}
 case 144:add("hatch");camera(P{0,-.74,-4.3},2.72,133+97*s,31-52*s,17,2.32);break;
 case 148:add("ceramic").explode(.67*(1-s),0,.51,.08,.41,0,.67,2);camera(P{0,4,3.46},1.53,51-38*s,44-29*s,-32+19*s,2.28);break;
 case 150:if(A){detailCam("sbay",9,-64,1.1);print(1,1.7,0,.24);}else {add("bfin");camera(P{0,-.79,0},4.31,51+79*s,53-28*s,27,2.4);}break;
