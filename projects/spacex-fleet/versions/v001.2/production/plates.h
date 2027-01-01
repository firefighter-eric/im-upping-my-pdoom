// A separate virtual camera sees the anatomy behind a hero shot. Its true
// crease edges are plotted onto the cyclorama, behind all physical surfaces.
float plate(int id){
 switch(id){
  case 8:return .36;
  case 14:case 24:case 38:case 50:case 62:case 100:case 110:case 126:case 150:return .62;
  case 1:case 20:case 42:case 70:case 72:case 92:case 103:case 106:case 129:case 158:case 208:return .42;
  case 30:case 34:return .54;
  case 163:case 165:case 167:case 169:case 171:return .38;
  case 230:return .47;
  default:return 0;
 }
}
void Shot::plateScene(){
 clearView();l.info={t,.435*t+1.36*u,0,0};
 float x=.47*u+.29*ramp(-.06,.37,u)+.24*ramp(.58,1.02,u);
 int id=cut.beat;
 float r=.52+.48*cosf(3.14159*x);
 auto drawing=[&](string obj,float sz,float dx,float tilt,float angle,float rise=0.f,float split=.48f){
  auto& m=add(obj);
  m.explode(split*r,.65,.58,.094*sz,.29,rise,.65,1);
  camera(P{0,rise,0},sz*expmix(1.09,.72,x),-29+81*x,tilt+25*x,angle-51*x,2.36,dx,.26-.39*x);
 };
 switch(id){
 case 8:case 158:case 171:
  drawing("rbank",9.25,id==8?.39:-.31,-91,39,1.22,.67);break;
 case 14:drawing("merlin",2.21,.55,-43,66,0,.91);break;
 case 1:drawing("pump",1.8,-.8,12,55);break;
 case 20:drawing("merlin",1.99,-.59,42,66);break;
 case 24:drawing("kestrel",1.23,.15,-84,11,0,.86);break;
 case 30:case 34:case 38:case 42:
  drawing(id==30?"merlin":id==42?"mvac":"md",id==42?5.45:2.38,id==38?-.51:.59,-14,47);break;
 case 50:drawing("leg",4.85,.62,-13,56,0,.83);break;
 case 62:drawing("twentyseven",6.51,-.11,-82,65,1.15);break;
 case 70:case 72:drawing("md",2.08,-.26,9,92);break;
 case 92:drawing("cbm",2.6,.74,54,91);break;
 case 100:case 103:case 106:drawing("dock",id==100?2.67:2.26,id==106?-.72:.62,51,17);break;
 case 110:drawing("bus",4.76,0,19,59,0,.87);break;
 case 126:drawing("r1",3.81,.69,6,38);break;
 case 129:drawing("r1",3.45,-.73,14,67);break;
 case 150:drawing("truss",9.82,.34,49,13);break;
 case 163:case 165:case 167:case 169:drawing(id<167?"merlin":"md",2.34,.57,9,123);break;
 case 208:drawing("drive",2.61,.41,45,35);break;
 case 230:drawing("twentyseven",9.71,-.23,-74,37,1.12,.34);break;
 default:abort();
 }
 print(1,1.7,0,.24);
}
