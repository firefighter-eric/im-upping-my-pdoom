// Screen typography and projection of hardware coordinates in the central exposure.
P projectLabel(const Lens& l,P xyz){
 P d=xyz-l.eye.xyz;
 float z=simd_dot(l.az.xyz,d);
 float scale=H*l.ax.w/max(.0001f,z);
 return P{640*(1+l.ay.w)+scale*simd_dot(l.ax.xyz,d),360*(1-l.az.w)-scale*simd_dot(l.ay.xyz,d),z};
}
int pen(const Lens& l,float x,float y){
 float cut=x/1280.f+l.ink.z*(y/720.f-.5);
 if(l.ink.x>.75&&l.ink.y>cut)return PAPER;
 return l.info.z==1||l.info.z==3||l.info.z==5?INK:PAPER;
}
// Audio analysis trace. The cursor samples the original, unwarped mix.
void osc(Paper&p,Shot&s,float x,float y,float w,float amp,int ink,float alpha){
 if(alpha<=.01)return;
 float px=x,py=y,ay=y;
 const int samples=84;
 const auto& a=energy.at("attack");const auto& b=energy.at("bass");
 for(int j=0;j<=samples;j++){
  int i=std::clamp(s.frame+j-54,0,3839);
  float dx=x+w*(j/float(samples)),gain=sm(0,5,j)*sm(samples,samples-6,j);
  float y1=y-(a[i]-.24)*amp*gain,y2=y+(.88*b[i]-.06)*amp*gain;
  if(j){
   p.line(px,py,dx,y1,ink,.89,.84*alpha);
   p.line(px,ay,dx,y2,RED,1,alpha*.85);
  }
  if(j==54){p.line(dx,y-amp-4,dx,y+amp+4,ink,1,.45*alpha);p.dot(dx,y1,2.45,RED,alpha);}
  if(j%7==0)p.line(dx,y-2,dx,y+2,ink,.81,alpha*.56);
  px=dx;py=y1;ay=y2;
 }
 p.line(x,y,x+w,y,ink,.6,.29*alpha);
 p.text("114 BPM",x,y+amp+20,13,ink,mono,0,.9,alpha*.84);
}
void mechanicalIndex(Paper&p,Shot&s){
 int id=(s.cut.beat-163)/2;
 const string names[]={"FALCON 1","FALCON 9","FALCON 9","FALCON HEAVY","SUPER HEAVY"};
 const string desc[]={"猎鹰 1 号","猎鹰 9 号  v1.0","猎鹰 9 号  Block 5","重型猎鹰","超级重型助推器"};
 const string stat[]={"01","09","09","27","33"},motor[]={"MERLIN 1C","MERLIN 1C","MERLIN 1D","MERLIN 1D","RAPTOR 3"};
 const string form[]={"1","3 × 3","1 + 8","3 × 9","20 + 10 + 3"};
 float u=s.u,r=sm(-.06,.23,u);
 float lift=29*(1-r);
 p.block(0,0,354,720,0xf4f3ef,.985);
 p.text("一级发动机排布",42,58,19,INK,cn,0,1);
 p.text("0"+std::to_string(id+1)+" / 05",317,57,13,INK,mono,1,1.4);
 for(int k=0;k<5;k++){
  p.block(44+k*55,78,49,3,k==id?RED:INK,k>id?.21:1.);
  p.array(k,68+k*55,665,19,1,0,true);
 }
 p.text(stat[id],39-lift,246,165,INK,cond,0,-2,r);
 p.text(motor[id],46,287,24,RED,sans,0,.2,r);
 p.line(44,308,314,308,INK,.84,.42);
 p.text(names[id],44,362+lift,51,INK,cond,0,.4,r,274);
 p.text(desc[id],45,396,20,INK,cn,0,.6,r);
 p.text(form[id],310,580,22,INK,mono,1,.8,r);
 float radius=id==3?75:66;
 p.array(id,138,515,radius*(.93+.069*r+.076*s.hit),sm(-.08,.66,u),s.t);
 p.line(44,619,314,619,INK,1,.4);
 p.block(54+55*id,703,29,2,RED);
 float mid=640*(1+s.l.ay.w);
 float x=s.t*70;
 float a=sm(.23,.5,u)*(1-sm(.81,.99,u));
 p.dial(mid,362,302-19*r,x,PAPER,.71*a,112);
 for(int j:{-1,1})p.cross(mid+339*j,362,6,ORANGE,a);
 for(int k:{-1,1})p.line(mid+k*317,362,mid+k*296,362,ORANGE,2,a);
}
void comparison(Paper&p,Shot&s){
 float k=sm(.01,.28,s.u),out=1-sm(.91,1.,s.u);
 p.dim(640,655,292,.62*out);
 p.text("RAPTOR",61,78,44,PAPER,cond,0,1,k*out);
 p.text("三代猛禽",61,109,19,PAPER,cn,0,1.4,k*out);
 for(int i=0;i<3;i++){
  P v=projectLabel(s.l,P{(i-1)*1.97f,-1.6,0});
  float a=sm(.16*i,.16*i+.18,s.u)*out;
  p.block(v.x-33,607,66,2,RED,a);
  p.text("0"+std::to_string(i+1),v.x,662,50,PAPER,cond,.5,1,a);
 }
}
void scales(Paper&p,Shot&s){
 int id=s.cut.beat;
 if(id==40){
  p.block(387,696,506,24,INK,.9);
  p.text("02    /    FALCON 9",399,713,13,PAPER,mono,0,1);
  p.block(888,696,5,24,RED);
  return;
 }
 if(id==1||id==20||id==30||id==34||id==70||id==72||id==158||id==108||id==92){
  float r=sm(.34,.65,s.u)*sm(.975,.84,s.u);
  float x=640+s.l.ay.w*640,y=360*(1-s.l.az.w);
  float sz=id==1?252:id==20?283:id==30?303:id==34?313:id==158?305:id==92?232:id==108?308:158;
  int fg=pen(s.l,x,y);
  p.dial(x,y,sz+31*(1-r),31*s.t,fg,.68*r,96);
  if(id==72)for(int j:{-1,1}){
   auto pt=projectLabel(s.l,P{4.25f*j,0,0});p.dial(pt.x,pt.y,sz+31*(1-r),-51*s.t,fg,.67*r,54);
  }
  if((id==30||id==34||id==70||id==158)&&s.u>.46f)p.illuminate(s);
 }
}
P pin(Shot&s,int j){
 int id=s.cut.beat;
 float side=j?1.f:-1.f;
 // A camera ray is used for the very tight macro shots. Other views have
 // stable world positions or track the transform of the moving assembly.
 P target=s.l.eye.xyz+s.l.eye.w*(s.l.ax.w*s.l.az.xyz+side*.077f*s.l.ay.xyz);
 float angle=45.f*rad;
 switch(id){
  case 1:case 4:case 20:target=P{0,.39,0};break;
  case 14:target=P{0,j?14.64f:1.3f,0};break;
  case 24:target=P{0,j?1.23f:14.65f+3*s.lockTo(25,14),0};break;
  case 38:target=P{0,61.5,0};break;
  case 42:target=P{0,45.76f+7.8f*s.lockTo(44,23)-(j?1.73f:0.f),0};break;
  case 46:target=P{cosf(angle)*2,40.88,sinf(angle)*2};break;
  case 50:target=P{1.39f,j?1.06f:3.54f,1.39f};break;
  case 54:target=P{0,.67,0};break;
  case 62:target=P{j?0.f:2.14f,j?1.41f:40.43f,0};break;
  case 66:target=P{2.86,41.1,1.48};break;
  case 68:target=P{0,j?.35f:-.55f,0};break;
  case 78:target=point(s.objects[0].poses[32],P{-4.25,39.9,0});break;
  case 82:target=point(s.objects[0].poses[32],P{-4.25,.78,0});break;
  case 86:target=point(s.objects[0].poses[32],P{-2.86,3.45,1.37});break;
  case 92:target=P{0,1.05,-.41};break;
  case 94:target=P{0,5.77,0};break;
  case 100:target=P{0,j?7.08f:5.01f,0};break;
  case 106:target=P{0,6.935,-1.135};break;
  case 108:target=P{j?.78f:0.f,0,.23};break;
  case 114:target=P{j?0.f:.851f,j?0.f:2.04f,.093};break;
  case 126:target=P{0,j?6.91f:1.49f,0};break;
  case 129:target=P{0,j?-.89f:.55f,0};break;
  case 144:target=P{0,-.85,-4.2};break;
  case 150:target=P{0,j?66.51f:73.45f,0};break;
  case 176:target=P{0,8.57,5.52};break;
  case 180:target=point(s.objects[0].poses[42],P{5.61,8.08,13.84});break;
  case 186:target=P{0,72.3f+26*sqf(s.u)*s.lockTo(188,18),0};break;
  case 190:target=point(s.objects[0].poses[0],P{0,66.1,0});break;
  case 198:case 222:target=P{5.27f,id==198?126.5f:131.2f,j?-7.2f:0.f};break;
  case 204:target=point(s.objects[0].poses[0],P{0,34.74,-4.39});break;
  case 227:target=P{5.21,131.2,0};break;
  case 230:target=P{j?65.f:-68.f,1.06f,0};break;
 }
 return projectLabel(s.l,target);
}
void extra(Paper&p,Shot&s){
 int id=s.cut.beat;
 float u=s.u,k=sm(.03,.21,u),alpha=sm(.007,.14,u)*(1-sm(.86,1.,u));
 if(id>=163&&id<=171){mechanicalIndex(p,s);return;}
 if(id==154){comparison(p,s);return;}
 scales(p,s);
 for(int j=0;j<2;j++){
  F box=j?s.l.boxB:s.l.boxA;if(box.z<1)continue;
  float x=box.x,y=box.y,w=box.z,h=box.w;
  int col=j?PAPER:INK,fg=pen(s.l,x+w*.5,y+h);
  float a=sm(1,64,w)*alpha;
  if(id!=40&&id!=88&&id!=137&&id!=230&&id!=114){
   float dx=x>640?x:x+w,dy=y+h*(j?.4:.72);
   P hit=pin(s,j);
   float ax=hit.x,ay=hit.y;
   if(hit.z>0&&ax>12&&ay>9&&ax<1267&&ay<705&&((dx>640&&ax<dx-41)||(dx<640&&ax>dx+41))){
    int tint=pen(s.l,ax,ay);
    float reveal=k*sm(38,145,w);
    float elbow=dx+((dx>640)?-29.f:29.f);
    p.line(ax,ay,mix(ax,elbow,reveal),mix(ay,dy,reveal),tint,.85,.63*a);
    p.line(elbow,dy,dx,dy,RED,1.65,a*reveal);
    p.dot(ax,ay,3.5,RED,a);p.ring(ax,ay,10,tint,.9,.9*a);
    p.ring(ax,ay,16+9*s.phase,RED,1.2,(1-s.phase)*a,0,216);
   }
  }
  p.line(x,y,x+w,y,RED,2,a);
  p.line(x,y+h,x+w,y+h,fg,1,.81*a);
  p.block(x,y+h-24,w,24,j?INK:PAPER,.965);
  p.text(j?s.callB:s.callA,x+6,y+h-7,13,col,mono,0,1.1,a,max(1.f,w-25));
  p.block(x+w-5,y+h-24,5,24,RED);
  if(id==88||id==137)p.block(id==137?x:x+w-3,0,3,720,RED);
  else if(id!=40&&w>55){
   for(int h1=0;h1<2;h1++){
    float edge=h1?x+w:x;
    p.line(edge,y-6,edge,y+9,fg,1,a);
    p.line(edge,y+h-7,edge,y+h+4,fg,1,a);
   }
   float b=4+6*s.tick;
   p.block(x+w-20,y+h-12-b*.5,b,b,col,a*.86);
  }
 }
 if(id==40)return;
 switch(id){
  case 8:osc(p,s,66,544,219,26,PAPER,alpha);break;
  case 14:case 100:case 126:case 150:case 50:osc(p,s,67,570,220,23,INK,alpha);break;
  case 30:case 34:case 158:case 1:osc(p,s,66,520,223,25,pen(s.l,109,513),alpha);break;
  case 20:osc(p,s,988,534,222,25,PAPER,alpha);break;
  case 108:case 129:case 70:osc(p,s,67,id==108?524:92,173,19,pen(s.l,97,id==108?527:92),alpha);break;
  case 54:case 137:case 198:case 222:osc(p,s,67,554,204,23,pen(s.l,66,506),alpha);break;
 }
 if(s.headline.empty())return;
 bool shortForm=s.placement>=3,right=s.placement==1||s.placement==4;
 float x=right?1216:62,y=shortForm?624:268;
 int fg=pen(s.l,x+(right?-97:97),y);
 if(id==216||id==66||id==142||id==124||id==202)fg=PAPER;
 if(id==30)alpha*=sm(.19,.43,u);
 bool tab=id==4||id==68||id==112||id==144||id==196||id==216||id==176||id==202||id==86;
 if(tab)fg=PAPER;
 auto veil=[&](float d){p.veil(x+(right?-78:78),y+13,shortForm?343:461,d*alpha,fg==INK);};
 if(shortForm){
  if(tab){
   float len=(id==4?267:id==112?245:id==68?230:id==144?214:id==176?214:id==196?223:id==202?216:181);
   p.block(x+(right?12-len:-14),y-44,len,94,INK,.9*alpha);
  }else veil(.91);p.block(x+(right?7:-12),y-36,3,72,RED,alpha);}
 else{
  veil(.73);
  int sign=right?-1:1;
  p.line(x,y-76,x+sign*246*k,y-76,fg,1,.6*alpha);
  p.block(x+(right?-52:0),y-77,52,3,RED,alpha);
  p.text(id==208?"STARSHIP   /   PAYLOAD":id>=158?"STARSHIP   /   PROPULSION":id==62?"FALCON   /   HEAVY":id==38?"FALCON   /   BLOCK 5":"FALCON   /   PROPULSION",x,y-93,14,fg,mono,right,.8,alpha);
 }
 float off=(right?-1:1)*(1-k)*17;
 p.text(s.headline,x+off,y,shortForm?46:76,fg,cond,right,.83,alpha,shortForm?428:366);
 p.text(s.copy,x,y+37,shortForm?21:24,fg,cn,right,1,alpha,375);
 float a=alpha*sm(.09,.27,u);
 p.text(s.figure,x,y+119-7*a,64,fg==INK?RED:ORANGE,cond,right,.57,a,355);
 p.text(s.legend,x,y+149,19,fg,cn,right,.53,a,363);
}
