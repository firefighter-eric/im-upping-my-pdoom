case 176:{
 studio(6);float q=lockTo(177,15),r=lockTo(178,13);
 auto& a=add("mount");for(int n=1;n<=20;n++)a.poses[n]=Y((n-1)*18)*T(0,-.23*q,1.21*q)*Y(-(n-1)*18);
 M tr=T(0,5.9+5.61*r,0);
 add("boost",tr);jetsAt(tr,"super-heavy-b23",19,.99,.94,.59);
 camera(P{3.51,8.69,-3.51},expmix(3.14,12.81,q)*(1+.51*r),131-33*drift,38+23*arc,31-39*drift,2.37);
 window(1,918,85,269,"RELEASE");type("MOUNT","发射台支承机构","","",3);
 break;}
case 178:{
 M pad=T(0,-5.9,0);auto& a=add("mount",pad);
 for(int n=1;n<=20;n++)a.poses[n]=pad*Y((n-1)*18)*T(0,-.23,1.21)*Y(-(n-1)*18);
 M qd=T(-5.356,65.546,-18.615);auto& q=add("qd",qd);
 q.poses[41]=q.poses[42]=qd*pivot(P{-4.423,0,-12.866},Y(-48));
 float h=lockTo(179,14);camera(P{0,19+36*drift,-4.4},expmix(42.1,113,h)*(1-.28*tail),33-35*drift,-24+8*arc,24-31*arc,1.84,.092);
 l.fx.y=1.1-.58*flow;break;}
case 180:{
 // Insert: sound of the quick-disconnect, replayed close, relative to the tower.
 studio(0);float q=lockTo(180,13,3),r=lockTo(182,12);
 auto& a=add("qd");
 a.poses[41]=pivot(P{-4.423,0,-12.866},Y(-41*r));
 a.poses[42]=a.poses[41]*T(0,0,-1.04*q);
 auto pivotPt=point(a.poses[42],P{5.356,8.083,13.3});
 camera(pivotPt,expmix(1.45,5.42,q)*(1+1.21*r),-37+73*drift,23-43*flow,34-62*arc,2.61,0,0,4.6,-.38);
 window(1,883,69,311,"QUICK DISCONNECT");type("QD","快速断开接口","","",3);break;}
case 182:{
 float q=lockTo(184,29,3);
 camera(P{0,32+19*drift,0},expmix(38,144,q)*(1-.41*tail),-61+92*arc,-39+33*flow,69-39*drift,1.92);
 l.fx.y=.61*(1-flow);break;}
case 194:{
 float r=lockTo(195,16);camera(P{0,7.8+19*drift,0},expmix(12.26,72,r)*(1-.36*tail),167-82*drift,-41+35*flow,43-38*arc,1.98,-.12);
 break;}
case 196:{
 studio(1);auto& m=add("bfin");
 float r=lockTo(197,14);
 m.explode(1-r,.76,.45,.62,.31,0,.53,1);
 camera(P{0,-.56,0},expmix(6.82,3.98,r)*(1-.63*tail),51+103*drift,-48+69*flow,38-73*arc,2.31);
 print(1,1.16-1.4*sm(.18,.71,u),-.19,.24);
 type("GRID FIN","超级重型栅格翼","","",3);break;}
case 198:case 222:{
 bool ship=id==222;
 float q=ship?lockTo(227,78):lockTo(202,64),r=lockTo(id+2,24);
 float rail=ship?131.2:126.5;
 camera(P{0,rail-12+31*(1-q),-8.2},expmix(ship?117:141,ship?69:83,r)*(1-.45*tail),12+44*drift,13-26*flow,19-21*arc,2.55,.19);
 window(1,914,74,297,ship?"S43  /  PIN":"B23  /  RAIL",sm(.04,.23,u));
 window(2,958,478,252,"CHOPSTICKS",sm(.21,.43,u));
 break;}
case 202:{
 studio(6);float v=126.5-.55*expf(-4*flow)*sinf(13*flow);
 add("boost",T(0,v-64.639,0));add("arms",T(0,v-18.6,-12.05));
 add("tower",T(0,0,-34.5));
 camera(P{5.18,v+.11,0},expmix(4.89,12.81,drift)*(1-.47*tail),63+54*drift,31-37*arc,-27+33*flow,2.31,0,0,8,-.52);
 type("CAPTURE","承力托轨","","",3);
 break;}
case 204:{
 camera(P{0,29,0},expmix(43.5,21.9,drift)*(1-.37*tail),-44+68*arc,18-32*flow,13+34*drift,2.53,0,.13);
 window(1,903,84,284,"PAYLOAD BAY");break;}
case 216:{
 studio(3);add("ship");
 camera(P{5.71-1.88*drift,6.02+8.77*flow,1.16},expmix(5.88,16.62,arc)*(1-.51*tail),54-61*drift,17-38*arc,-52-37*flow,2.13,0,0,7,-.25);
 l.info.y+=1.83*flow;type("FLAP","后襟翼","","",3);
 break;}
case 218:{
 float q=lockTo(221,38);
 camera(P{0,19+5*drift,0},expmix(47.94,69.1,q)*(1-.34*tail),-57+73*drift,-15+22*flow,23-37*arc,2.32);
 break;}
case 230:{
 float q=lockTo(232,30),r=lockTo(235,26);
 camera(P{0,58,0},expmix(206.1,171,q)*(1-.073*r-.14*tail),23-23*q,0,0,9,0,.029);
 l.fx.x=-.029*.5+58/l.eye.w;
 l.design={1,sm(.02,.43,u),1-sm(.41,.53,u),0};
 window(1,53,191,177,"01",sm(.14,.32,u));window(2,66,382,169,"33",sm(.25,.47,u));break;}
case 238:{
 studio(0);auto& bank=add("rbank");
 float q=lockTo(240,29),r=lockTo(241,14);
 bank.explode(q,.89,.51,.73,.24,1.72,.61,4);
 camera(P{0,1.26,0},expmix(9.62,23.7,q)*(1-.17*r),0,-90+34*drift,11-36*flow,2.6);
 print(.99,1.7,0,.126);l.fx.w=1-sm(141.67,143.74,t);break;}
