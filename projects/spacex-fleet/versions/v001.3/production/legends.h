// A single locked block. Readable through the hold, clear before the next whip.
void legend(Paper &p,Shot &s){
 int id=s.cut.beat;
 bool white=s.l.info.z==1||s.l.info.z==5||s.l.info.z==3;
 float f=s.frame-s.cut.start,left=s.cut.end-s.frame;
 float a=sm(id<0?8:1,id<0?21:10,f)*sm(1,10,left);
 if(s.headline.empty())return;
 if(id==14||id==38){
  const float length=id==14?21.3:70;
  float opacity=sm(13,21,f)*sm(2,13,left);
  auto bottom=projectLabel(s.l,P{0,0,0});
  auto top=projectLabel(s.l,P{0,length,0});
  float shift=id==14?-86:77;
  float start=bottom.x+shift;
  p.line(start,bottom.y,top.x+shift,top.y,INK,.85,.4*opacity);
  for(int q=0;q<=10;q++){
   P v=projectLabel(s.l,P{0,length*q*.1,0});
   float w=q%5==0?9:4;
   p.line(v.x+shift-w,v.y,v.x+shift+w,v.y,q%5?INK:RED,q%5?.8:1.6,opacity*(q%5?.51:.93));
  }
 }
 if(id==154){
  float b=sm(9,20,f)*sm(1,12,left);
  for(int i=0;i<3;i++){
   P v=P{(i-1)*2.28f,-1.3f,0}-s.l.eye.xyz;
   float x=640+720*s.l.ax.w*simd_dot(s.l.ax.xyz,v)/simd_dot(v,s.l.az.xyz);
   p.line(x-19,628,x+19,628,ORANGE,2.6,b);
   p.text("RAPTOR "+std::to_string(i+1),x,669,32,PAPER,cond,.5,1.64,b);
  }
  p.text("三代猛禽",59,66,23,PAPER,cn,0,2,a);
  return;
 }
 if(id>=162&&id<=165){
  int n=id-162;const string number[]={"01","09","09","27"};
  const string name[]={"单机","方阵","环形","三芯并联"};
  p.text(number[n],65,384,157,PAPER,cond,0,0);
  p.block(69,407,43+34*n,3,ORANGE);
  p.text(name[n],68,462,28,PAPER,cn,0,1);
  return;
 }
 if(id==166){
  auto &h=hubs.at("super-heavy-b23");
  for(int i=0;i<33;i++){
   int cue=i>=30?167:i>=20?169:171;
   float q=sm(beatF.at(cue)-5,beatF.at(cue),s.frame)*(1.-sm(beatF.at(cue+1)+3,beatF.at(cue+2)-1,s.frame));
   if(q<=0)continue;
   P center=h[i];center.y=i>=30?0:i>=20?.074:.25;
   P d=point(s.objects.front().poses[i+1],center)-s.l.eye.xyz;
   float size=720*s.l.ax.w/simd_dot(d,s.l.az.xyz);
   float x=640*(1+s.l.ay.w)+size*simd_dot(d,s.l.ax.xyz);
   float y=360*(1-s.l.az.w)-size*simd_dot(d,s.l.ay.xyz);
   float r=.628*size;
   p.ring(x,y,r,ORANGE,1.95,.94*q,-15,252);
   p.ring(x,y,r,PAPER,.95,.78*q,261,332);
   p.dot(x,y,2.3,ORANGE,.9*q);
  }
 }
 if(id==73){
  p.text("27",59,182,127,PAPER,cond,0,0,a);
  p.text("一级发动机",181,176,23,PAPER,cn,0,.8,a);
  return;
 }
 bool right=s.placement==1||s.placement==4,corner=s.placement>=3;
 float x=right?1215:65,y=corner?610:303;
 int fg=white?INK:PAPER,spot=white?RED:ORANGE;
 float dir=right?-1:1;
 p.veil(x+102*dir,y+33,corner?394:472,(id==224?.97:corner?.79:.71)*a,white);
 string section=id<30?"FALCON  1":id<62?"FALCON  9":id<92?"FALCON  HEAVY":id<112?"DRAGON":id<124?"STARLINK":"STARSHIP";
 float b=sm(0,11,f)*sm(0,7,left);
 if(!corner){
  p.text(section,x,y-89,15,fg,mono,right,1.93,.92*a);
  p.line(x,y-70,x+dir*245,y-70,fg,1,.46*a);
  p.line(x,y-70,x+dir*47*b,y-70,spot,3.5,a);
 }else p.block(x-14*dir,y-32,4,68*b,spot,a);
 p.text(s.headline,x,y,corner?45:69,fg,cond,right,.82,a,corner?460:369);
 p.text(s.copy,x,y+38,corner?22:24,fg,cn,right,.67,a,corner?525:382);
 if(s.figure.empty())return;
 float k=sm(6,16,f)*a;
 p.text(s.figure,x,y+123,62,spot,cond,right,.64,k,354);
 p.text(s.legend,x,y+157,20,fg,cn,right,.32,k,392);
}
