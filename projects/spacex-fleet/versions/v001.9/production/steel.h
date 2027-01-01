case 124:{
 camera(P{-.85+1.7*flow,6.3+5.6*drift,4.52},expmix(1.96,6.45,arc)*(1-.42*tail),-46+92*drift,-16+22*arc,55-81*drift,2.1,0,0,7);
 l.info.y+=drift*1.67;type("STARHOPPER","星虫试验箭","","",3);break;}
case 126:{
 float q=lockTo(128,30);camera(P{0,9,0},expmix(8.93,23.37,q)*(1-.36*tail),-33+171*drift,-17+34*arc,-31+39*q,2.4,.226);
 window(1,915,81,284,"RAPTOR");window(2,991,507,208,"HOP",sm(.24,.54,u));break;}
case 129:{
 studio(0);auto& m=add("r1");
 float q=lockTo(130,17),close=lockTo(131,16,1);
 m.explode(q*(1-close),.81,.93,.295,.32,0,.91,1);
 camera(P{0,.74-.66*q,0},expmix(.66,4.82,q)*(1-.43*close-.44*tail),11+132*drift,22-56*arc,39+29*drift,2.52,0,0,9,-.25);
 print(.996,-.14+1.35*sm(.02,.39,u)-1.37*sm(.51,.93,u),.18,.192);
 window(1,930,80,278,"CHAMBER");window(2,73,459,277,"NOZZLE",sm(.1,.31,u));
 type("RAPTOR","猛禽发动机","","",4);break;}
case 132:{
 float r=lockTo(134,27),close=lockTo(136,18);
 camera(P{0,25,0},expmix(18.32,37.73,r)*(1-.28*close+.24*tail),-49+74*drift,-38+62*flow,-41+58*arc,1.96,0,-.043);
 window(1,972,488,236,"SN15",sm(.06,.25,u));break;}
case 137:{
 float q=lockTo(140,37),hit=lockTo(140,16,2),exit=lockTo(142,20);
 float b=sm(.19,.43,u)*(1-sm(.72,.97,u));
 if(b>.01)detail(1,1280-432*b,0,434,720,"SN15     /     IGNITION");
 float mid=25-9*hit+9*exit;
 camera(P{0,mid,0},expmix(46,67,q)*(1-.32*hit+.36*exit-.13*tail),-46+83*drift,1+3*drift,31-31*q,2.69,.18-.213*b);
 l.fx.x=(mid-1)/l.eye.w;
 l.az.w=.017*bell(f-beatF.at(141),6.82);break;}
case 150:{
 float q=lockTo(152,28),r=lockTo(153,13,1);
 camera(P{0,83-20*q,0},expmix(13.34,142,q)*(1-.39*tail),-118+131*drift,15-28*arc,72-51*q-25*r,2.81,.236);
 window(1,928,73,268,"S43");window(2,961,501,233,"B23",sm(.18,.43,u));break;}
case 174:{
 float r=lockTo(175,16);
 camera(P{0,-.33-3.2*drift,0},expmix(7.95,27,r)*(1-.33*tail),6+52*drift,-63+52*r,22+32*drift,2.6,.05,.132);
 break;}
