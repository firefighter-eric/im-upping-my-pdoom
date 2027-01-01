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
 l.az.w=.017*bell(f-beatF.at(141),3.41);break;}
case 142:{
 float q=lockTo(143,14);
 camera(P{0,21+14.3*(.43*u+.57*q),-4.15},expmix(3.35,9.3,q)*(1-.49*tail),138+77*drift,31-44*flow,62-44*drift,2,0,0,8,-.24);
 type("S43","星舰飞船","","",3);break;}
case 144:{
 studio(1);float r=lockTo(145,14);
 auto& m=add("hatch");m.explode(.795*(1-r),1.67,.39,.91,.26,0,.55,1);
 camera(P{0,-.41,-3.6},expmix(9.68,3.28,r)*(1-.48*tail),131+86*drift,-17+43*flow,38-43*drift,2.29,0,0,6,-.5);
 print(.99,1.18-1.31*sm(.03,.98,u),-.16,.18);
 window(1,925,72,268,"ACCESS");type("PAYLOAD","载荷舱门","","",3);
 break;}
case 146:{
 float q=lockTo(147,15);
 camera(P{-.74+1.16*drift,40+2.14*flow,4.12},expmix(1.15,5.46,q)*(1-.28*tail),-32+73*drift,29-27*arc,-43+51*flow,2.45,-.106,0,16);
 break;}
case 148:{
 studio(0);
 auto& m=add("ceramic");
 float q=lockTo(148,10,2),r=lockTo(149,12,2);
 m.explode(1-.55*q-.45*r,0,2.11,.213,.44,0,.67,2);
 float path=.31*q+.19*u+.50*r;
 camera(P{-1.18+1.81*path,5.21-7.69*path,3.71},expmix(3.76,8.33,path)*(1-.54*tail),-57+73*path,33-31*path,21+36*path,1.89,0,0,4,-.21);
 print(.99,1.04-1.29*sm(.01,.41,u),.25,.14);
 window(2,61,465,262,"TILES");break;}
case 150:{
 float q=lockTo(152,28),r=lockTo(153,13,1);
 camera(P{0,83-20*q,0},expmix(13.34,142,q)*(1-.39*tail),-118+131*drift,15-28*arc,72-51*q-25*r,2.81,.236);
 window(1,928,73,268,"S43");window(2,961,501,233,"B23",sm(.18,.43,u));break;}
case 154:{
 studio(0);float a=lockTo(154,11,2),b=lockTo(155,11);
 for(int i=0;i<3;i++){
  float g=i==0?.8+.2*front:i==1?a:b;
  auto& m=add(i==0?"r1":i==1?"r2":"r3",T((i-1)*1.97,.205+(1-g)*(i==1?-1:1)*3.96,0)*Y(34+88*drift));
  m.explode(.67*(1-g),.63,.71,.37,.34,0,.66,1);
 }
 camera(P{0,0,0},expmix(3.55,4.29,a),-26+29*drift,8-9*flow,19-19*a,2.68);
 print(1,.91-1.16*drift,.07,.186);
 type("RAPTOR","三代猛禽");break;}
case 156:{
 studio(0);
 float q=lockTo(157,15),end=lockTo(158,10);
 auto& tr=add("truss");tr.explode(q*(1-end),1.49,.58,.68,.32,0,.59,1);
 camera(P{0,.51,2.94-2.94*q},expmix(3.87,12.59,q)*(1-.46*tail),149+82*drift,9-69*flow,38-42*arc,2.36,0,0,6,-2.08);
 print(.994,-.15+1.34*sm(.18,.81,u),-.16,.207);
 type("INTERSTAGE","热分级环","","",3);break;}
case 158:{
 studio(0);auto& bank=add("rbank");
 float i=lockTo(159,14),j=lockTo(160,17),k=lockTo(161,15),end=lockTo(162,11,1);
 for(int n=1;n<=33;n++){
  P v=hubs.at("super-heavy-b23")[n-1];
  float q=1-(n<=20?k:n<=30?j:i);
  float angle=22*q,off=q*(1.02+.19*sin(7.1*n));
  bank.poses[n]=T(v.x*.93*off,-off*(n<=20?7.2:n<=30?5.23:3.64),v.z*.93*off)*Y(angle);
 }
 bank.explode(.75*(1-i),.79,.22,.62,.52,1.67,.76,4);
 camera(P{0,-4.5+5.6*drift,0},expmix(18.8,12.82,.76*k+.24*end)*(1-.36*tail),-32+32*k,-21-69*k,52-52*k+19*tail,2.48,.236*k);
 print(1,1.23-1.55*sm(.24,.71,u),-.22,.133);
 type("RAPTOR 3","猛禽 3   /   超级重型","33","20 + 10 + 3");
 break;}
case 163:case 165:case 167:case 169:case 171:{
 studio(0);int j=(id-163)/2;
 const char* keys[]={"merlin","box","octa","twentyseven","rbank"};
 const float span[]={2.36,4.21,4.83,10.44,12.17};
 float q=lockTo(id+1,16),r=lockTo(id+1,8,3);
 auto& bank=add(keys[j]);float d=1-q;
 bank.explode(.72*d,.58,.21,.075*span[j],.36,j?1:0,.59,j==0?1:4);
 float h=span[j];
 camera(P{0,j?.61f:-.51f,0},h*(1-.321*d+.09*r-.19*tail),0,-90+52*d,48*d-9*r-5*tail,2.49,.284,-.006);
 print(.99,1.31-1.56*sm(.11,.62,u),-.31,j==4?.14:.195);
 type("ARRAY","一级发动机");break;}
case 173:{
 studio(0);add("rbank");
 camera(P{0,.61,0},expmix(13.3,6.41,flow),0,-90+19*drift,-9+34*drift,2.45,.284*(1-flow));
 break;}
case 174:{
 float r=lockTo(175,16);
 camera(P{0,-.33-3.2*drift,0},expmix(7.95,27,r)*(1-.33*tail),6+52*drift,-63+52*r,22+32*drift,2.6,.05,.132);
 break;}
