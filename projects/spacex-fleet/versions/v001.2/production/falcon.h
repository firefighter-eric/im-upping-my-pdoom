// Cold open. A wall of individual fittings collapses into the first engine.
case -1:{
 studio(0);float pull=.64*lockTo(0,12)+.36*lockTo(1,14,0);
 auto& m=add("merlin");m.explode(1-pull,.85,1.34,.28,.92,0,.92,1);
 camera(P{0,.52-.67*pull,0},expmix(.84,1.95,pull)*(1-.52*tail),-45+96*drift,17-57*pull,39-70*drift,1.64,0,0,9,-.15);
 print(1,1.24-1.56*sm(.21,.68,u),-.25,.4);l.fx.w=.45+.55*sm(-.04,.116,t);break;}
case 1:{
 studio(0);auto& m=add("merlin");
 float r=lockTo(2,14),q=lockTo(3,13),exit=lockTo(4,10);
 m.explode(.85*q,.79,1.02,.13,.08,0,.75,1);
 camera(P{0,-1.19+.31*r+1.13*q,0},expmix(.76,2.47,r)*(1+.42*q-.51*exit),8+52*drift,-88+12*r+51*q,53-69*r-35*q,2.32,.26,0,4);
 type("MERLIN 1C","梅林 1C   /   一级发动机","01","液氧  /  煤油");
 window(1,964,475,240,"FEED",sm(.36,.63,u));
 break;}
case 4:{
 studio(1);float slide=lockTo(5,16),zoom=lockTo(6,12,1);
 auto& a=add("pump");a.explode((1-.39*slide-.61*zoom),1.03,1.17,.245,.47,0,.67,1);
 camera(P{.08-.18*zoom,.04+.27*drift,0},expmix(2.44,.68,zoom)*(.91+.24*u-.46*tail),-62+142*drift,26-48*flow,-57+26*slide+61*zoom,2.11,0,0,9,-.23);
 print(1,.72-.87*sm(.24,.82,u),.28,.29);
 window(1,893,73,314,"FEED");window(2,929,443,278,"MERLIN 1C",sm(.23,.38,u));
 type("TURBOPUMP","涡轮泵与管路","","",3);break;}
case 7:{
 studio(0);auto& o=add("rbank");float q=1-lockTo(8,14);
 o.explode(.52*q,.84,.36,.24,.29,1.2,.44,4);
 camera(P{0,1,0},expmix(3.58,14,1-q),0,-79-11*flow,76-76*flow,2.6);
 print(1,1.21-1.31*flow,.15,.125);break;}
case 8:{
 studio(0);float land=lockTo(10,30),go=lockTo(13,17,2),fin=lockTo(14,10);
 add("one",T(-68,0,0));add("nine",T(-27,74*(1-lockTo(10,26)),0));
 add("heavy",T(15,78*(1-lockTo(11,29)),0));stack(T(65,168*(1-lockTo(12,26)),0));
 float mid=44+14*land-29*fin;
 camera(P{-8-27*fin,mid,0},expmix(62,151,land)*(1+.11*u-.14*go-.42*fin),-27+36*drift,7-7*land,35-35*land-15*fin,3.38,.21,-.065);
 l.fx.x=.0325+mid/l.eye.w;
 l.info.y=.04*t+3.42*drift;break;}
case 14:{
 float r=lockTo(16,29),q=lockTo(18,17);
 camera(P{0,12.2-1.52*r,0},expmix(4.4,22.8,r)*(1+.09*drift-.61*tail),-59+112*drift,-3+6*flow,76-54*r-27*q-21*tail,2.56,.23);
 l.design={1,sm(.01,.41,u),1-sm(.35,.5,u),0};
 l.punch.w=sm(.18,.40,u)*(1-sm(.53,.83,u));
 window(1,939,74,279,"01   MERLIN");window(2,981,493,228,"02   KESTREL",sm(.32,.57,u));break;}
case 20:{
 studio(0);float q=lockTo(21,15);
 auto& m=add("merlin");m.explode(.43*(1-q),.62,.66,.067,.08,0,.41,1);
 camera(P{0,-.13-.47*q,0},expmix(3.38,1.85,q)*(1-.49*tail),32+119*drift,-31-54*flow,37-68*drift,2.18,-.24);
 type("1 × MERLIN","猎鹰 1 号   /   一级动力","05","共发射 5 次",1);
 break;}
case 22:{
 studio(0);float q=lockTo(23,16),r=lockTo(23,7,3);
 auto& m=add("pump");m.explode(1-.72*q-.28*r,.31,1.87,.28,.58,0,.87,1);
 camera(P{0,.21,0},expmix(.71,2.34,q)*(1-.53*tail),8+98*flow,46-45*flow,8+70*drift,2.2,0,0,8,-.25);
 print(1,1.28-1.57*sm(.11,.79,u),-.33,.33);break;}
case 24:{
 float q=lockTo(25,14),r=lockTo(26,15),s=lockTo(27,11);
 camera(P{0,14.2+2.19*q+.55*r,0},8.9+1.8*q+6.2*r-8.8*tail,24-57*drift,7-14*flow,41+21*drift+21*s,2.32);
 l.punch.w=sm(.05,.42,u)*(1-sm(.61,.91,u));
 window(1,873,482,312,"KESTREL",sm(.06,.29,u));window(2,281,61,262,"MERLIN 1C",sm(.19,.43,u));break;}
case 28:{
 float q=lockTo(29,15);camera(P{0,-.41-1.26*drift,0},expmix(1.72,6.15,q)*(1+.12*drift-.49*tail),9+32*drift,-26+19*flow,16+38*drift,2.2);
 l.punch.w=.3;break;}
case 30:case 34:{
 bool ring=id==34;studio(ring?0:1);
 float e=lockTo(id+1,17),g=lockTo(id+2,15),c=lockTo(id+3,14),q=1-.61*e-.39*g;
 auto& o=add(ring?"octa":"box");
 swarm(o,9,q,1.48,1.43);
 o.explode(q,.55,.13,.09,.12,1,.58,4);
 camera(P{0,.67-2.28*q,0},(4.9+q*2.08-.41*c)*(1-.52*tail),6-6*g,-22-68*g+7*tail,38-38*g+(ring?-1:1)*22*tail,2.75,.265,0);
 print(1,1.16-1.52*sm(.03,.55,u),-.18,.205);
 type(ring?"OCTAWEB":"FALCON 9",ring?"猎鹰 9 号   /   Block 5":"猎鹰 9 号   /   v1.0",ring?"1 + 8":"3 × 3",ring?"梅林 1D  /  环形排布":"梅林 1C  /  方形排布");
 break;}
case 38:{
 float q=lockTo(39,15);camera(P{0,15+20*q,0},expmix(6.4,57,q)*(1+.21*u),122-147*drift,7-9*flow,65-53*q,2.7,-.18);
 type("BLOCK 5","猎鹰 9 号","70 m","标准整流罩构型",1);
 window(1,62,493,252,"PAYLOAD");break;}
case 40:{
 studio(1);add("nine");
 float q=lockTo(41,18),r=lockTo(42,9);
 camera(P{0,34-19*r,0},expmix(78,25,r),-45+60*drift,-4+4*drift,22-22*q+44*r,6.);
 detail(1,-305*(1-front)-361*r,0,387,720,"01    /    OCTAWEB");
 detail(2,893+285*(1-lockTo(41,13))+361*r,0,387,720,"03    /    GRID FINS");
 type("02    /    F9","猎鹰 9 号","","",3);break;}
case 42:{
 float a=lockTo(44,29),s=lockTo(45,12,1);
 camera(P{0,44.5+3.05*a,0},9+5*a-6*s,39-96*drift,-29+23*arc,52+21*drift,2.5,0,0,5,-.59);
 window(1,896,461,305,"M VAC");window(2,294,61,246,"NOZZLE",sm(.19,.34,u));break;}
case 46:{
 float r=lockTo(48,25),a=lockTo(49,10,1);
 camera(P{1.65+.51*r,40.94+.3*(1-r),1.65+.51*r},expmix(1.48,5.19,r)*(1-.42*a),112-104*arc,14+51*drift,41-72*flow,2.3,-.16,.01,6,-.36);
 window(1,886,71,293,"GRID FIN");window(2,65,482,248,"HINGE",sm(.35,.53,u));
 break;}
case 50:{
 float r=lockTo(52,25);camera(P{0,5.7-2.61*r,0},expmix(4.3,17.99,r)*(1-.56*tail),-53+91*drift,-28+37*r,-42+49*r,2.4,.22);
 window(1,941,72,261,"LINKAGE");window(2,996,495,198,"04",sm(.25,.47,u));break;}
case 54:{
 float r=lockTo(56,29),q=lockTo(58,20);
 camera(P{0,10.6+13*drift,0},expmix(19,66,r)*(1-.11*q-.21*tail),30-44*drift,-38+33*arc,31-32*r,2.19,.25);
 window(1,962,79,240,"DESCENT",sm(.02,.32,u));break;}
case 59:{
 float q=lockTo(60,16),r=lockTo(61,16);
 camera(P{0,4,0},10.81+6*drift-5.41*tail,4+43*drift,1+4*r,6-6*q,2.5);
 l.fx.x=3.63/l.eye.w;l.fx.y=.93*q*(1-.53*drift);break;}
case 78:{
 float x=lockTo(79,14),y=lockTo(81,22);
 camera(P{0,24-13*drift,0},expmix(22,63,x)*(1+.27*y-.21*tail),47-64*drift,-16+28*arc,49-77*flow,2.67);
 window(1,913,63,284,"SIDE BOOSTER",sm(.12,.39,u));break;}
case 82:{
 float q=lockTo(84,26),z=lockTo(85,12);
 camera(P{0,27+14*(1-drift),0},expmix(42,74,q)*(1-.16*z-.25*tail),-42+53*drift,-21+22*q,-27+31*flow,2.5);
 l.fx.x=.57;l.fx.y=.45*u;window(1,82,88,238,"BURN");break;}
case 88:{
 // The space between two pads holds still for a beat, then the camera moves back.
 float r=lockTo(89,17),q=lockTo(90,21);
 float mid=10+13.43*q;
 float b=sm(.006,.214,u)*(1-sm(.61,.92,u));
 if(b>.01)detail(1,-511*(1-b),0,511,720,"LANDING     /     01");
 float impact=bell(f-beatF.at(89),3.2);
 camera(P{0,mid,0},40+23*q-9*tail,-24+43*drift,1.7+2.31*flow,6-6*r+.73*impact,3.66,.385*b,.017*impact);
 l.fx.x=(mid-.61)/l.eye.w;l.fx.y=1.09*r*(1-.8*flow);
 break;}
