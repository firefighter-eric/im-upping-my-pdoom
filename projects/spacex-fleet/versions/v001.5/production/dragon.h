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
case 112:{
 studio(1);float q=lockTo(113,18,2),r=lockTo(114,9);
 auto& m=add("laser");m.explode(.89*(1-q),1.06,1.22,.04,.36,0,.77,1);
 camera(P{0,.012,0},expmix(.62,.312,q)*(1-.17*r),-14+69*drift,27-43*arc,48-81*drift,2.12,0,0,8,-.063);
 print(1,1.36-1.64*sm(.04,.84,u),.28,.26);
 type("LASER LINK","星间激光链路","","",3);break;}
