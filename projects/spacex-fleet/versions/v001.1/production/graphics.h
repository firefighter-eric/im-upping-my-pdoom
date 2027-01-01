// Typography and kinetic diagrams in display space. Points coincide with output pixels.
constexpr int INK=0x121417,PAPER=0xfaf9f6,RED=0xee351c,ORANGE=0xff5031;
const char *cn="PingFangSC-Semibold",*sans="HelveticaNeue-Bold",*cond="DINCondensed-Bold",*mono="Menlo-Bold";
struct Paper{
 CGContextRef g;
 Paper(unsigned char* bytes){
  memset(bytes,0,W*H*4);auto cs=CGColorSpaceCreateDeviceRGB();
  g=CGBitmapContextCreate(bytes,W,H,8,W*4,cs,uint32_t(kCGImageAlphaPremultipliedLast)|uint32_t(kCGBitmapByteOrder32Big));
  CGColorSpaceRelease(cs);CGContextSetAllowsAntialiasing(g,true);
 }
 ~Paper(){CGContextRelease(g);}
 void color(int c,float alpha=1){
  float r=(c>>16)/255.f,h=((c>>8)&255)/255.f,b=(c&255)/255.f;
  CGContextSetRGBFillColor(g,r,h,b,alpha);CGContextSetRGBStrokeColor(g,r,h,b,alpha);
 }
 void line(float x,float y,float a,float b,int ink,float w=1,float alpha=1){
  color(ink,alpha);CGContextSetLineWidth(g,w);CGContextMoveToPoint(g,x,H-y);CGContextAddLineToPoint(g,a,H-b);CGContextStrokePath(g);
 }
 void block(float x,float y,float w,float h,int c,float alpha=1){
  color(c,alpha);CGContextFillRect(g,CGRectMake(x,H-y-h,w,h));
 }
 void dim(float x,float y,float r,float strength){
  auto space=CGColorSpaceCreateDeviceRGB();
  CGFloat vals[]={.015,.023,.038,strength,.015,.023,.038,0.};
  CGFloat stops[]={0.,1.};
  auto gradient=CGGradientCreateWithColorComponents(space,vals,stops,2);
  CGPoint center=CGPointMake(x,H-y);
  CGContextDrawRadialGradient(g,gradient,center,0,center,r,0);
  CGGradientRelease(gradient);CGColorSpaceRelease(space);
 }
 void ring(float x,float y,float r,int c,float w=1,float alpha=1,float from=0,float end=360){
  if(r<=0||end<=from)return;
  color(c,alpha);CGContextSetLineWidth(g,w);CGContextAddArc(g,x,H-y,r,from*rad,end*rad,0);CGContextStrokePath(g);
 }
 void dot(float x,float y,float r,int c,float a=1){
  color(c,a);CGContextFillEllipseInRect(g,CGRectMake(x-r,H-y-r,2*r,2*r));
 }
 void cross(float x,float y,float r,int c,float alpha=1){
  line(x-r,y,x+r,y,c,1,alpha);line(x,y-r,x,y+r,c,1,alpha);
 }
 void text(string str,float x,float y,float z,int ink,const char* font,float align=0,float spacing=0,float alpha=1,float limit=1280){
  if(str.empty()||alpha<=0)return;
  NSString* content=[NSString stringWithUTF8String:str.c_str()];
  auto f=CTFontCreateWithName((__bridge CFStringRef)[NSString stringWithUTF8String:font],z,nil);
  NSDictionary* attrs=@{(__bridge id)kCTFontAttributeName:(__bridge id)f,(__bridge id)kCTKernAttributeName:@(spacing),(__bridge id)kCTForegroundColorFromContextAttributeName:@YES};
  NSAttributedString* strn=[[NSAttributedString alloc] initWithString:content attributes:attrs];
  CTLineRef line=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)strn);
  float width=CTLineGetTypographicBounds(line,nil,nil,nil),scale=min(1.f,limit/max(.01f,width));
  CGContextSaveGState(g);color(ink,alpha);CGContextTranslateCTM(g,x-width*scale*align,H-y);
  CGContextScaleCTM(g,scale,scale);CGContextSetTextMatrix(g,CGAffineTransformIdentity);CGContextSetTextPosition(g,0,0);CTLineDraw(line,g);
  CGContextRestoreGState(g);CFRelease(line);CFRelease(f);
 }
 void dial(float x,float y,float r,float angle,int c,float opacity=1,int ticks=72){
  ring(x,y,r,c,.8,.5*opacity);
  ring(x,y,r+6,RED,2,opacity,angle,angle+43);
  ring(x,y,r+6,c,1,.85*opacity,angle+178,angle+212);
  for(int i=0;i<ticks;i++){
   float a=(i*(360.f/ticks)+angle*.24)*rad,cs=cosf(a),sn=sinf(a),d=i%6?3:10;
   line(x+cs*(r+10),y+sn*(r+10),x+cs*(r+10+d),y+sn*(r+10+d),c,i%6?.7:1.5,.72*opacity);
  }
 }
 void tag(float x,float y,float tx,float ty,string name,float t,int col){
  dot(x,y,3.4,RED);ring(x,y,8,col,1,.75);float k=tx+(x<tx?-1:1)*32;
  line(x,y,mix(x,k,t),mix(y,ty,t),col,.8,.79);line(k,ty,tx,ty,RED,1.6,t);
  text(name,tx,ty-7,13,col,mono,x<tx?1:0,.4,t);
 }
 void nozzle(float x,float y,float r,int color,float alpha,float fill){
  dot(x,y,r,PAPER,alpha);ring(x,y,r,color,1.35,alpha);ring(x,y,r*.85,color,.9,alpha);
  dot(x,y,r*.64,color,alpha*(.22+.78*fill));ring(x,y,r*.55,color,.8,alpha);
  if(r>23){
   ring(x,y,r*.40,PAPER,1,alpha*.65);dot(x,y,r*.32,color,alpha);
   for(int j=0;j<18;j++){float a=j*20*rad;dot(x+r*.92*cosf(a),y+r*.92*sinf(a),r*.023,color,alpha);}
  }
 }
 void array(int id,float x,float y,float r,float anim,float t,bool small=false){
  const string keys[]={"falcon-1","falcon-9-v1-0","falcon-9","falcon-heavy","super-heavy-b23"};
  const float spans[]={1,1.935,1.88,6.46,5.1},rr[]={.54,.224,.22,.065,.094};
  float scale=r/spans[id];auto& data=hubs.at(keys[id]);
  if(!small){
   line(x-r-22,y,x+r+22,y,INK,.7,.34);line(x,y-r-22,x,y+r+22,INK,.7,.34);
   for(int i:{-1,1})for(int j:{-1,1})cross(x+i*(r+6),y+j*(r+6),5,INK,.55);
   if(id==3)for(int j:{-1,0,1})dial(x+j*4.25*scale,y,1.82*scale,-40*t,INK,.96,36);
   else dial(x,y,r,-45*t,INK,.97,90);
  }
  float spin=small?0:(1-anim)*.17;
  for(auto a:data){
   float q=hypotf(a.x,a.z);
   bool red=id==0||((id==1||id==4)&&q<1.6*(id==1?.4:1))||(id==2&&q>.8)||(id==3&&fabs(a.x)>2);
   float dx=scale*(a.x*cos(spin)-a.z*sin(spin)),dy=scale*(a.x*sin(spin)+a.z*cos(spin));
   if(small)dot(x+dx,y+dy,r*rr[id],red?RED:INK);
   else nozzle(x+dx,y+dy,r*rr[id]*(.8+.2*anim),red?RED:INK,1,anim);
  }
 }
 void illuminate(const Shot& s){
  int id=s.cut.beat;
  const auto& a=hubs.at(id==30?"falcon-9-v1-0":id==34?"falcon-9":id==70?"falcon-heavy":"super-heavy-b23");
  float reveal=id==30?.25f:id==34?.01f:id==70?.34f:.54f;
  float v=(s.u-reveal)/(1-reveal);
  if(v<0||v>=1)return;
  const auto& l=s.l;
  for(int i=0;i<a.size();i++){
   P m=a[i];if(id==158&&i<30)m.y=.247;
   float start=(id==158?(i>=30?0:i>=20?.13:.26):id==34?(hypot(m.x,m.z)>.4?.14:0.):id==70?(m.x< -2?0:m.x<2?.13:.26):.095*(i/3));
   float k=sm(start,start+.09,v)*(1-sm(.78,.99,v));
   P d=m-l.eye.xyz;
   float factor=H*l.ax.w/simd_dot(d,l.az.xyz);
   float x=640*(1+l.ay.w)+factor*simd_dot(d,l.ax.xyz);
   float y=360*(1-l.az.w)-factor*simd_dot(d,l.ay.xyz);
   float r=factor*(id==158?.48:.43);
   float spin=s.t*175+i*29;
   ring(x,y,r*1.04,ORANGE,1.6,k*.84,spin,spin+267);
   ring(x,y,r*.91,PAPER,.95,k*.85,spin+184,spin+276);
   dot(x,y,2.7,ORANGE,k);cross(x,y,7,PAPER,k*.53);
  }
 }
 void layout(const Shot& s){
  int id=(s.cut.beat-163)/2;
  const string names[]={"FALCON 1","FALCON 9","FALCON 9","FALCON HEAVY","SUPER HEAVY"};
  const string desc[]={"猎鹰 1 号","猎鹰 9 号  v1.0","猎鹰 9 号  Block 5","重型猎鹰","超级重型助推器"};
  const string stat[]={"01","09","09","27","33"},type[]={"MERLIN 1C","MERLIN 1C","MERLIN 1D","MERLIN 1D","RAPTOR 3"};
  float r=sm(0,.31,s.u);
  for(int i=0;i<34;i++)line(40*i,0,40*i,720,INK,.55,.077);
  for(int i=0;i<19;i++)line(0,i*40,1280,i*40,INK,.55,.077);
  text("01   /   FIRST STAGE",56,62,15,INK,mono,0,1.6);text("一级发动机排布",284,62,17,INK,cn,0,2);
  text("0"+std::to_string(id+1)+"   /   05",1222,62,16,INK,mono,1,2);
  line(58,80,1222,80,INK,1.3);
  block(58,79,52,3,RED);
  array(id,644,340,(id==3?250:211)*(1+.077*s.hit),r,s.t);
  text(stat[id],59,372,192,INK,cond,0,-2);
  text(type[id],64,415,25,RED,sans);
  text(id==0?"ENGINE":"ENGINES",65,454,15,INK,mono,0,3);
  const string config[]={"1","3 × 3","1 + 8","3 × 9","20 + 10 + 3"};
  text(config[id],1221,465,36,RED,mono,1,.1,sm(.02,.23,s.u));
  text(names[id],1221,346,50,INK,cond,1,0,1,294);
  text(desc[id],1219,391,22,INK,cn,1,1.1,1,300);
  for(int i=0;i<5;i++){
   float x=165+i*238;
   float width=202;
   line(x-width/2,590,x+width/2,590,i==id?RED:INK,i==id?3:1,i==id?1:.25);
   array(i,x-51,635,30,1,0,true);
   text(stat[i],x+22,652,42,i==id?RED:INK,cond,0,0,i==id?1:.48);
  }
 }
};
void draw(unsigned char* bytes,Shot& s){
 Paper p(bytes);int id=s.cut.beat;float u=s.u,t=s.t;
 bool light=s.l.info.z==1||s.l.info.z==3||s.l.info.z==5;
 int fg=light?INK:PAPER,red=light?RED:ORANGE;
 float k=sm(0,.16,u),out=1-sm(.90,1.,u),opacity=sm(0,.095,u)*out;
 if(id==30||id==34||id==70||id==158)p.illuminate(s);
 if(id==204)p.dim(157,664,582,.86*opacity);
 if(id==204){
  // Four groups of six mark the total, not the geometry of the deployed satellites.
  for(int j=0;j<24;j++){
   float a=sm(.065+.025*j,.130+.025*j,u)*out;
   float x=79+15*j+11*(j/6);
   p.block(x,530,9,17,0x11131e,.66*opacity);
   p.block(x,530,9,17,j%6==0?ORANGE:PAPER,a);
  }
 }
 if(id>=163&&id<=171){p.layout(s);return;}
 if(id==238){
  p.block(0,0,W,H,0x030508,.83);
  p.text("飞 回",640,341,85,PAPER,cn,.5,5);
  p.block(545,377,190,2,RED);
  p.text("SPACEX    /    FLIGHT SYSTEMS",640,421,18,PAPER,mono,.5,3);
  p.text("音乐    Drone Logic      /      原片混音    豹儿zzz    ·    BV1bGmRzzEJv",640,641,18,PAPER,cn,.5,1,.94);
  return;
 }
 if(id==8){
  p.text("飞 回",62,251,105,PAPER,cn,0,2,k);
  p.block(65,283,232*k,3,RED);
  p.text("SPACEX",62,355,71,PAPER,cond,0,3,opacity);
  p.text("飞行器图鉴",66,403,27,PAPER,cn,0,5,opacity);
  p.text("2008    /    2026",65,458,17,PAPER,mono,0,1,opacity);
  return;
 }
 if(id==230){
  p.text("从第一次入轨，到两级回收",55,93,33,INK,cn,0,1,opacity);
  p.text("SPACEX    /    2008 + 2026",57,132,17,INK,mono,0,.9,opacity);
  const string names[]={"猎鹰 1 号","猎鹰 9 号","重型猎鹰","星舰"};
  const float xs[]={-68,-27,15,65},hs[]={21.3,70,70,124.4};
  float y0=360-360*s.l.az.w+58*720/s.l.eye.w;
  for(int i=0;i<4;i++){
   float z=s.l.ax.w+(xs[i]*s.l.az.x)/s.l.eye.w;
   float x=640+720*xs[i]*s.l.ax.x*s.l.ax.w/(s.l.eye.w*z);
   float y=360-s.l.az.w*360-(hs[i]-58)*720*s.l.ax.w/(s.l.eye.w*z);
   float alpha=sm(.015*i,.16+.028*i,u)*out;
   p.text(names[i],x,y0+40,21,INK,cn,.5,.6,alpha);
   p.text(i==0?"21.3 m":i==3?"~124 m":"70 m",x,y-17,21,INK,mono,.5,.3,alpha);
   p.line(x-35,y0+6,x+35,y0+6,RED,2,alpha);
  }
  for(int i=0;i<=120;i+=10){float y=y0-i*720/s.l.eye.w;
   p.line(1158,y,1174,y,INK,1,.7);
   if(i%20==0)p.text(std::to_string(i),1188,y+5,17,INK,mono);
  }
  return;
 }
 if(id==173){p.dial(644,340,211,96,RED,1-sm(.25,.87,u),90);return;}
 if(id==-1||id==7||id==28||id==73||id==178||id==190||id==218||id==59)return;
 if(id==174){
  p.dim(101,104,369,.74*opacity);
  p.text("33",62,171,128,PAPER,cond,0,0,opacity);
  p.text("猛禽 3   /   同步点火",67,212,22,PAPER,cn,0,1,opacity);
  return;
 }
 if(id==227){
  float reveal=sm(.06,.31,u)*out;
  p.dim(974,200,388,.42*reveal);
  P d=P{5.254f,131.2f-.58f*expf(-5*u)*sinf(11*u),0}-s.l.eye.xyz;
  float scale=H*s.l.ax.w/simd_dot(d,s.l.az.xyz);
  p.tag(640*(1+s.l.ay.w)+scale*simd_dot(d,s.l.ax.xyz),360*(1-s.l.az.w)-scale*simd_dot(d,s.l.ay.xyz),998,181,"CAPTURE",reveal,PAPER);
 }
 if(id==4||id==68||id==114||id==124||id==142||id==156||id==92){
  float x=640+36*sin(t*2),y=342+28*cos(t*2.8);
  p.dial(x,y,64,60*s.progress,RED,k*out,36);
  p.tag(x,y,377,183,id==4?"MERLIN 1C":id==68?"SIDE CORE":id==114?"SOLAR ARRAY":id==124?"HOPPER":id==142?"S43":id==156?"INTERSTAGE":id==227?"CAPTURE": "DRAGON",opacity,fg);
  return;
 }
 if(id==198||id==222||id==227){
  float anchor=beatF.at(id==198?202:227),dt=s.frame-anchor;
  float pulse=sm(-8,0,dt)*(1-sm(2,16,dt));
  float x=640,y=360;
  {
   P d=P{5.254f,id==198?126.5f:131.2f,0}-s.l.eye.xyz;
   float q=H*s.l.ax.w/simd_dot(d,s.l.az.xyz);
   x=640*(1+s.l.ay.w)+q*simd_dot(d,s.l.ax.xyz);
   y=360*(1-s.l.az.w)-q*simd_dot(d,s.l.ay.xyz);
  }
  float size=29+.96*max(dt,0.f)*5;
  p.ring(x,y,size,ORANGE,2,pulse);p.ring(x,y,size+7,PAPER,.75,pulse);
 }
 if(id==54||id==82||id==132||id==137||id==182||id==194||id==198||id==214||id==222){
  int x=id==194?68:1204;
  for(int j=-13;j<=13;j++){float y=360+j*14+fmod(t*102,14);
   p.line(x,y,x+(j%5?8:19),y,fg,.95,.47);}
  p.block(x-6,359,36,3,red);p.cross(x+11,113,6,fg,.7);p.cross(x+11,602,6,fg,.7);
 }
 if(id==214||id==82)return;
 auto a=s.label;
 if(a.name.empty())return;
 if(a.pos==3){
  bool dark=id==78||id==94||id==118||id==186||id==204||id==210||id==194;
  float x=57, y=613;
  if(id==24||id==42||id==110||id==132||id==182||id==88)y=101;
  if(id==42||id==110||id==132||id==88)x=60;
  if(dark){
   if(id!=204)p.dim(157,664,582,.86*opacity);
   fg=PAPER;
  }
  p.block(x,y-31,4,70*opacity,red);
  p.text(a.name,x+18+(1-k)*25,y,39,fg,cond,0,.9,opacity);
  p.text(a.sub,x+18,y+36,22,fg,cn,0,1,opacity);
  return;
 }
 if(id==158||id==30||id==1||id==38||id==14||id==150){
  opacity*=sm(.10,.27,u);
  k=sm(.10,.27,u);
 }
 if(id==46){opacity*=sm(.18,.38,u);p.dim(1180,453,392,.74*opacity);}
 if(id==198)p.dim(115,309,545,.63*opacity);
 if(id==1||id==30||id==34||id==158||id==20){
  float x=640+s.l.ay.w*640;
  float r=id==1?224:id==158?271:235;
  float alpha=sm(.2,.45,u)*out;
  p.dial(x,360,r,27+s.t*15,fg,alpha*.86);
  for(int j:{-1,1})p.cross(x+j*(r+30),360,6,red,alpha);
 }
 bool right=a.pos==1;
 float x=right?1212:66,y=308;
 float width=(id==62||id==150||id==198||id==222)?380:409;
 if(id==38){y=452;width=337;}
 if(id==46||id==106||id==146){y=428;width=310;}
 if(id==1){y=263;}
 if(id==30||id==34||id==158)width=344;
 if(id==198||id==222)y=276;
 if(id==54||id==137)y=288;
 if(id==158)p.dim(106,308,504,.89*opacity);
 float align=right?1:0,sg=right?-1:1;
 int num=id<30?1:id<62?2:id<92?3:id<110?4:id<126?5:id<142?6:id<174?7:8;
 p.text("0"+std::to_string(num)+"   /   "+(id<92?"FALCON":id<110?"DRAGON":id<126?"STARLINK":"STARSHIP"),x+2,y-95,15,fg,mono,align,1.8,opacity*.84);
 p.line(x,y-77,x+sg*(width*.72)*k,y-77,fg,.95,.48*out);
 p.line(x,y-77,x+sg*49*k,y-77,red,3,out);
 p.text(a.name,x+sg*(1-k)*27,y+4,77,fg,cond,align,.9,opacity,width);
 p.text(a.sub,x,y+47,25,fg,cn,align,.8,opacity,width+12);
 float reveal=sm(.14,.29,u)*opacity;
 p.text(a.stat,x,y+147-9*reveal,68,red,cond,align,.9,reveal,width);
 p.text(a.caption,x,y+176,20,fg,cn,align,.6,reveal,width);
}
