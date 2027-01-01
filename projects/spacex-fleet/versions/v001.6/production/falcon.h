case 8:{
 studio(0);float land=lockTo(10,16),go=lockTo(13,17,2),fin=lockTo(14,10);
 add("one",T(-68,0,0));add("nine",T(-27,74*(1-lockTo(10,15)),0));
 add("heavy",T(15,78*(1-lockTo(11,21)),0));stack(T(65,168*(1-lockTo(12,26)),0));
 float mid=44+14*land-29*fin;
 camera(P{-8-27*fin,mid,0},expmix(62,151,land)*(1+.11*u-.14*go-.42*fin),-27+36*drift,7-7*land,35-35*land-15*fin,3.38,.21,-.065);
 l.fx.x=.0325+mid/l.eye.w;
 l.info.y=.04*t+3.42*drift;break;}
case 28:{
 float q=lockTo(29,15);camera(P{0,-.41-1.26*drift,0},expmix(1.72,6.15,q)*(1+.12*drift-.49*tail),9+32*drift,-26+19*flow,16+38*drift,2.2);
 l.punch.w=.3;break;}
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
