 case 92:case 94:{
  add("cbm").explode(.73*(1-s),.67,.41,.09,.15);
  camera(P{0,.69,-.41},2.53-1.39*s,9,56+32*s,39-65*s,2.29);
  if(A)print(.98,1.7,0,.41);break;}
 case 100:if(A){detailCam("cap",4.8,11);print(.985,1.7,0,.147);}
  else detailCam("dock",2.16,64);break;
 case 106:{auto& a=add("crew");a.poses[4]=pivot(P{0,6.935,-1.135},X(-118*lockTo(108,28)));
  camera(P{0,7.1,-1.03},2.17-.61*s,119-42*s,12+14*s,-18,2.22);break;}
 case 108:if(A){add("dock").explode(.64*(1-s),.47,.74,.22,.57);camera(P{0,0,0},2.53,0,86,41*s,2.6);print(.99,1.7,0,.3);}
  else{add("dock");camera(P{.78,0,.29},.77+.46*s,46+58*s,-23+71*s,19,2.5);}break;
 case 114:if(A){detailCam("laser",.39);print(.997,1.7,0,.42);}else detailCam("bus",4.9);break;
