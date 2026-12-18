// 「再加一个零」. Screen test in beats, 1920 x 1080. CoreText/CoreGraphics, macOS.
#include <CoreGraphics/CoreGraphics.h>
#include <CoreText/CoreText.h>
#include <algorithm>
#include <array>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <future>
#include <map>
#include <string>
#include <vector>
using namespace std;
using P=CGPoint;
using RGB=int;
constexpr int W=1920,H=1080,N=W*H;
constexpr RGB ink=0x100f10,cream=0xfff3df,red=0xff531e,hot=0xff8a3e,darkred=0xe53c0a;
const char *mono="Menlo-Regular", *heavy="AvenirNext-Heavy", *han="PingFangSC-Semibold", *ital="Baskerville-Italic";
const double tau=2*M_PI;
inline double sat(double x){return clamp(x,0.,1.);}
double ease(double a,double b,double t){double x=sat((t-a)/(b-a));return x*x*(3-2*x);}
double arrive(double t){return 1-pow(1-sat(t),4);}
double rnd(unsigned int i){i^=i>>16;i*=0x7feb352d;i^=i>>15;i*=0x846ca68b;i^=i>>16;return i/4294967296.;}
thread_local CGContextRef c;
thread_local CGColorSpaceRef cs=CGColorSpaceCreateDeviceRGB();
void push(double x=0,double y=0,double r=0,double s=1){CGContextSaveGState(c);CGContextTranslateCTM(c,x,y);CGContextRotateCTM(c,r);CGContextScaleCTM(c,s,s);}
void pop(){CGContextRestoreGState(c);}
void fade(double a){CGContextSetAlpha(c,sat(a));}
void fill(RGB k,double a=1){CGContextSetRGBFillColor(c,(k>>16)/255.,((k>>8)&255)/255.,(k&255)/255.,sat(a));}
void pen(RGB k,double w=1,double a=1){CGContextSetRGBStrokeColor(c,(k>>16)/255.,((k>>8)&255)/255.,(k&255)/255.,sat(a));CGContextSetLineWidth(c,w);}
void box(double x,double y,double w,double h,RGB k,double a=1){fill(k,a);CGContextFillRect(c,CGRectMake(x,y,w,h));}
void rect(double x,double y,double w,double h,RGB k,double l=1,double a=1){pen(k,l,a);CGContextStrokeRect(c,CGRectMake(x,y,w,h));}
void line(double x,double y,double u,double v,RGB k,double w=1,double a=1){pen(k,w,a);CGContextMoveToPoint(c,x,y);CGContextAddLineToPoint(c,u,v);CGContextStrokePath(c);}
void oval(double x,double y,double rx,double ry,RGB k,double w=1,double a=1){
  auto f=CGRectMake(x-rx,y-ry,2*rx,2*ry);
  if(w<=0){fill(k,a);CGContextFillEllipseInRect(c,f);}
  else{pen(k,w,a);CGContextStrokeEllipseInRect(c,f);}}
void poly(const vector<P>& points,RGB k,double w,double a=1){
  CGContextAddLines(c,points.data(),points.size());
  if(w<=0){fill(k,a);CGContextFillPath(c);}else{pen(k,w,a);CGContextStrokePath(c);}}
void glow(double x,double y,double r,RGB k,double a){
  CGFloat rr=(k>>16)/255.,g=((k>>8)&255)/255.,b=(k&255)/255.;
  CGFloat col[]={rr,g,b,a,rr,g,b,a*.22,rr,g,b,0},loc[]={0,.27,1};
  CGGradientRef gr=CGGradientCreateWithColorComponents(cs,col,loc,3);
  CGContextDrawRadialGradient(c,gr,{x,y},0,{x,y},r,0);
  CGGradientRelease(gr);}
void star(double x,double y,double r){
  glow(x,y,r*1.7,red,.55);glow(x,y,r*.52,hot,.99);
  poly({{x-r,y},{x-3,y-3},{x,y-r*.58},{x+3,y-3},{x+r,y},{x+3,y+3},{x,y+r*.58},{x-3,y+3}},cream,0);
  oval(x,y,5,5,0xffffff,0);}
struct Type {CTLineRef line; CGRect bounds;};
Type type(const string &txt,const char*font,int sz){
  thread_local map<string,Type> cache;
  string key=string(font)+to_string(sz)+":"+txt;
  auto it=cache.find(key);if(it!=cache.end())return it->second;
  auto str=CFStringCreateWithCString(nullptr,txt.c_str(),kCFStringEncodingUTF8);
  auto fn=CFStringCreateWithCString(nullptr,font,kCFStringEncodingUTF8);
  auto f=CTFontCreateWithName(fn,sz,nullptr);
  const void *keys[]={kCTFontAttributeName,kCTForegroundColorFromContextAttributeName};
  const void *vals[]={f,kCFBooleanTrue};
  auto attrs=CFDictionaryCreate(nullptr,keys,vals,2,&kCFTypeDictionaryKeyCallBacks,&kCFTypeDictionaryValueCallBacks);
  auto astr=CFAttributedStringCreate(nullptr,str,attrs);auto l=CTLineCreateWithAttributedString(astr);
  Type ty{l,CTLineGetBoundsWithOptions(l,kCTLineBoundsUseGlyphPathBounds)};
  CFRelease(str);CFRelease(fn);CFRelease(f);CFRelease(attrs);CFRelease(astr);
  cache[key]=ty;return ty;}
void text(const string& t,double x,double y,int size,RGB k,const char *font=mono,double align=0,double a=1,double fit=0){
  if(t.empty()||a<=0)return;
  auto ty=type(t,font,size);auto b=ty.bounds;
  push(x,y);fill(k,a);
  CGContextScaleCTM(c,fit?fit/b.size.width:1,-1);
  CGContextSetTextMatrix(c,CGAffineTransformIdentity);
  CGContextSetTextPosition(c,-b.origin.x-b.size.width*align,-b.origin.y-b.size.height*.5);
  CTLineDraw(ty.line,c);pop();}
void grid(RGB k,double a,double step=90){
  for(int i=-14;i<=14;i++)line(960+i*step,0,960+i*step,H,k,1,a);
  for(int i=-8;i<=8;i++)line(0,540+i*step,W,540+i*step,k,1,a);}
void cross(double x,double y,double r,RGB k,double a=1){
  line(x-r,y,x+r,y,k,1.4,a);line(x,y+r,x,y-r,k,1.4,a);}
struct V{double x,y,z;};
V rot(V p,double ax,double az){
  double y=p.y*cos(ax)-p.z*sin(ax);
  return {p.x*cos(az)-y*sin(az),p.x*sin(az)+y*cos(az),p.y*sin(ax)+p.z*cos(ax)};}
P proj(V p){double m=5/(5-p.z);return{m*p.x,m*p.y};}
// Staggered crown and girdle, lower pavilion converging on a culet.
void jewel(double x,double y,double r,double phase,double pitch,double roll,bool bright=false){
  push(x,y,roll,r);
  struct Facet {vector<P> q;double z,shine;int idx;};
  vector<Facet> faces;
  auto face=[&](vector<V> v,int i){
    Facet f{{},0,0,i};
    for(auto p:v){f.q.push_back(proj(p));f.z+=p.z/v.size();}
    f.q.push_back(f.q[0]);f.shine=pow(.5+.5*sin(2.6*phase+i*3.41+f.z*5),5);
    faces.push_back(f);};
  V rings[5][16];double radii[]={.54,.8,1,1,.56},rows[]={-.62,-.51,-.29,-.245,.18};
  for(int j=0;j<5;j++)for(int i=0;i<16;i++){
    double a=phase+tau*(i+.5*(j==1||j==4))/16;
    rings[j][i]=rot({radii[j]*sin(a),rows[j],radii[j]*cos(a)},pitch,0);}
  V tip=rot({0,.91,0},pitch,0);
  face(vector<V>(rings[0],rings[0]+16),100);
  for(int i=0;i<16;i++){
    int h=(i+1)%16;
    for(int j=0;j<4;j++){
      V a=rings[j][i],b=rings[j][h],d=rings[j+1][i],e=rings[j+1][h];
      if(j==2){face({a,b,e,d},400+i);continue;}
      if(j==1){face({a,d,e},j*32+i);face({a,e,b},j*32+i+16);}
      else{face({a,b,d},j*32+i);face({d,b,e},j*32+i+16);}}
    face({rings[4][i],rings[4][h],tip},200+i);}
  sort(faces.begin(),faces.end(),[](auto&a,auto&b){return a.z<b.z;});
  for(auto &f:faces){
    auto q=f.q;int i=f.idx;double front=sat(f.z+.3);
    if(f.z>-.15)poly(q,bright?cream:ink,0,bright?.94:.7);
    RGB k=(i%8==3||i%7==2)?(bright?darkred:red):(bright?ink:cream);
    poly(q,k,0,(.012+.55*f.shine)*front);
    poly(q,k,(r>80?1.6:1.2)/r,(.22+.7*front));
    if(r>120&&front>.65&&i%3==0&&q.size()==4)for(int h=1;h<11;h++){
      double u=h/11.;P a=q[0],b=q[1],d=q[2];
      line(a.x+(b.x-a.x)*u,a.y+(b.y-a.y)*u,a.x+(d.x-a.x)*u,a.y+(d.y-a.y)*u,k,.9/r,.44);}}
  pop();}
void specimen(double b){
  grid(cream,.042);
  double xx=1342-21*b/8;
  glow(xx,540,645,0xbf360c,.23);
  double rad=294+5*b+25*(1-arrive(b/.9))+200*ease(7.35,8,b);
  push(xx,528,-.13+b*.012,rad/300);
  for(int i=0;i<8;i++)oval(0,0,325+i*10,325+i*10,cream,1,(i==4?.35:.094));
  for(int i=0;i<240;i++){
    auto a=tau*i/240+.061*b;double m=i%20?i%4?4:10:20;
    line(cos(a)*365,sin(a)*365,cos(a)*(365+m),sin(a)*(365+m),i%20?cream:red,i%20?1:2,.68);}
  line(-430,0,430,0,cream,1,.44);line(0,-430,0,430,cream,1,.32);
  for(int i=0;i<12;i++){
    push(0,0,-.48+i*.017);oval(0,0,448,98+i*1.45,i==1?red:cream,1,i==1?.94:.18);pop();}
  pop();
  double p=b*.37, tilt=.32*cos(.6*b),angle=-.18+.09*sin(b*.8);
  jewel(xx,528,rad,p,tilt,angle);
  push(xx,528,angle); double t=p+tau*2/16;
  P s=proj(rot({sin(t),-.29,cos(t)},tilt,0));
  star(s.x*rad,s.y*rad,(60+48*pow(cos(t),8))*(.8+.2*cos(b*tau)));pop();
  text("FIG. 01    /    DIAMOND",xx,940,21,cream,mono,.5,.69);
  int a=b>=4;double u=b-a*4;
  push(0,0);fade(arrive(u*2+.35)*(1-ease(3.62,4,u)));
  double left=128-40*(1-arrive(u*1.6));
  box(left,265,65,5,red);
  text(a?"COST   /   PER STONE":"LOT  003   /   GIA",left+90,268,26,cream,mono,0,.84);
  if(a==0){
    text("10",left-5,479,380,cream,heavy,0,1,456);
    text("ct",left+492,550,235,red,ital);
    text("一颗钻石",left,754,106,cream,han);
  }else{
    text("进价约",left,430,118,cream,han);
    text("$",left,635,182,red,heavy);
    text("1,750",left+125,647,213,cream,heavy,0,1,618);
  }
  line(126,841,852,841,cream,1,.53);
  text("DAY 61  /  365",128,882,22,cream,mono,0,.7);text("× 03",850,882,23,red,mono,1);
  pop();}
void machine(double b){
  // Drafting plate. The cabinet, jamb, coil vending rows and keypad share an oblique projection.
  double u=b-8;
  push(416-145*(1-arrive(u/.76))+3*u,545,-.018+.003*u,.91+.010*u);
  auto wall=[&](double x,double y,double w,double h,double d){
    vector<P> side={{x+w,y},{x+w+d,y-d*.47},{x+w+d,y+h-d*.47},{x+w,y+h},{x+w,y}};
    poly(side,0xd9d0bd,0);poly(side,ink,2.7);
    poly({{x,y},{x+d,y-d*.47},{x+w+d,y-d*.47},{x+w,y},{x,y}},ink,2.5);
    for(int i=1;i<d;i+=6)line(x+w+i,y-i*.47,x+w+i,y+h-i*.47,ink,1,.34);
    box(x,y,w,h,cream);rect(x,y,w,h,ink,3);
  };
  for(int i=-8;i<13;i++)line(70*i-530,568,70*i+210,220,ink,.9,.22);
  for(int i=0;i<40;i++)line(-355+i*6,438-i*2.82,213+i*6,438-i*2.82,ink,1,.18);
  for(int i:{-217,132})wall(i,360,45,44,40);
  wall(-248,-352,488,726,134);rect(-229,-333,448,688,ink,2);
  box(-211,-315,334,478,ink);
  for(int j=0;j<4;j++){
    double cy=-248+113*j;
    for(int i=0;i<3;i++){
      push(-146+104*i,cy);
      bool chosen=(j==1&&i==1);
      if(!chosen){
        for(int e=-1;e<=1;e++){
          double y=-28+3*e;
          rect(-30+21*e,y,18,52,cream,1.05,.66);
          line(-29+21*e,y+10,-13+21*e,y+10,cream,1,.58);
          line(-29+21*e,y+35,-13+21*e,y+35,cream,1,.58);
        }
      }else{
        glow(0,0,95,red,.97);jewel(0,-6+30*ease(7.3,8,u),39,b*.39,.16,-.21);
      }
      for(int h=0;h<11;h++)oval(-9+h*1.75,5,29+h,18+1.05*h,chosen?hot:cream,1,.27);
      line(-37,34,36,34,chosen?red:cream,2);
      box(-27,40,54,7,chosen?red:cream,.83);pop();
    }
    line(-207,cy+53,117,cy+53,cream,1.3,.84);
  }
  box(-207,192,326,129,ink);rect(-198,204,308,83,cream,2);box(-193,212,298,37,0x4c4944);
  text("P U S H",-44,269,16,cream,mono,.5);
  box(135,-312,71,39,darkred);text("VB2",170,-292,22,cream,heavy,.5);
  rect(137,-215,66,186,ink,2);
  box(143,-207,55,36,ink);box(144,-161,53,14,darkred);
  for(int j=0;j<4;j++)for(int i=0;i<3;i++)rect(146+17*i,-130+j*21,12,14,ink,1.4);
  rect(145,2,46,57,ink,2);line(153,20,181,20,ink,4);oval(169,38,9,9,ink,2);
  for(int j=0;j<10;j++)line(148,237+j*7,196,237+j*7,ink,2);
  for(int j=0;j<22;j++)line(271,222+j*5,346,187+j*5,ink,2,.73);
  line(-300,-352,-300,374,ink,1.4);for(int y:{-352,374}){line(-320,y,-258,y,ink,1);cross(-300,y,6,ink);}
  push(-329,11,-M_PI/2);text("SAN FRANCISCO    /    VB–02",0,0,18,ink,mono,.5);pop();
  pop();}
void pricing(double b){
  auto u=b-8;grid(ink,.066,64);machine(b);
  push(0,0);fade(arrive(u*1.45));
  text("自动售货机",882,283,94,ink,han);
  text("B2   /   RETAIL PRICE",1764,286,22,ink,mono,1);
  line(881,375,1764,375,ink,2);
  box(882,402,98,47,ink);text("标 价",931,425,30,cream,han,.5);
  string nums="875000";text("$",878,602,153,darkred,heavy);
  for(int j=0;j<6;j++){
    double x=1048+j*125+(j>2?44:0), stop=1.4+.56*j;
    double n=nums[j]-'0'-max(0.,stop-u)*6.3;
    int digit=floor(n);double f=n-digit;
    push(x,605);CGContextClipToRect(c,CGRectMake(-65,-95,130,190));
    for(int d=0;d<2;d++)text(to_string((digit+d+200)%10),0,202*(f-d),188,j>=3?darkred:ink,heavy,.5,1,114);
    pop();}
  text(",",1360,679,146,ink,heavy,.5);
  line(881,760,1764,760,ink,2);
  for(int j=0;j<90;j++){double x=883+j*4.2;box(x,794,1+2*rnd(j),43,ink);}
  text("ASTRA   /   GPT-6.2",1764,815,24,ink,mono,1);
  if(u>4.6){push(1516,876,-.088,1+.14*(1-arrive((u-4.6)*2)));fade(arrive((u-4.6)*2));
    text("真有人买？",0,0,55,darkred,han,.5);pop();}
  pop();}
// At the drop, facets fly outward from the point of sale.
void sold(double b){
  double u=b-16,l=arrive(u/.76),burst=exp(-u*3.6);
  glow(960,540,940,0xb72d0b,.54+.3*burst);
  push(960,542,.04*u);
  for(int i=0;i<280;i++){
    double a=rnd(i*721)*tau,dist=fmod(rnd(i*5+5)*1280+220*l+u*(47+60*rnd(i*735)),1280.);
    double h=dist*(1-(.008+.13*rnd(i+436)+.65*burst));
    line(sin(a)*dist,cos(a)*dist,sin(a)*h,cos(a)*h,i%3?red:cream,1+1.3*rnd(i*133),.5*ease(140,380,dist));}
  for(int i=0;i<22;i++){
    double a=i*tau/22,dist=(.4+.6*l)*(570+400*rnd(i*256+80)+22*u);
    double x=cos(a)*dist*1.23,y=sin(a)*dist*.77;
    jewel(x,y,(18+rnd(i*7+441)*100)*(1+.07*u),b*.33+i,.48*sin(i+b),a+.31*b);}
  pop();
  push(960,533,-.093+.012*u,.8+.2*l+.05*burst+.008*u+1.3*ease(7.55,8,u));
  text("DAY 66     /     OVERNIGHT SALES",0,-285,27,cream,mono,.5);
  text("SOLD",0,-26,460,cream,heavy,.5,.99,1214);
  if(u>.93){
    push(230,130,.06,.97+.34*(1-arrive((u-.93)*5)));box(-102,-72,551,145,red);
    text("卖出一颗",168,0,106,ink,han,.5);pop();}
  if(u>2.95){
    fade(arrive((u-2.95)*3));text("+ $875,000",0,299,75,cream,mono,.5);}
  pop();
  star(1370+160*sin(u),287-52*cos(u),87+42*cos(tau*b));
  box(0,0,W,H,cream,burst*.32);}
void title(double b){
  double u=b-24,t=.5*u;
  push(1390,524,-.22+.018*u,1+.45*exp(-u*4)+.018*u);
  glow(0,0,570,0xdd3406,.67);
  // A spinning set of oblique ellipses forms the hollow zero.
  for(int i=0;i<95;i++){
    double a=t+i*tau/95,sp=sin(a);
    double x=sp*79, y=cos(a)*69;
    push(x,y,sp*.26);
    oval(0,0,203+29*cos(a),318+21*sp,i%7?red:cream,i%7?1.75:1.2,.53+.42*cos(a));pop();
  }
  for(int i=0;i<135;i++){
    double a=rnd(52+i)*tau+.3*t,d=1-fmod(rnd(i*707+3)+u*.10,1.);
    double scale=.52+3*d*d,X=cos(a)*244*scale,Y=sin(a)*362*scale;
    if(X< -380||abs(Y)>443||X>514)continue;
    push(X,Y,a+M_PI_2);text("0",0,0,18+int(22*d),i%3?hot:cream,mono,.5,.72*(1-d));pop();}
  star(244*cos(1.65*t),370*sin(1.65*t),110+50*sin(b*tau));
  pop();
  text("ONE MORE",136,281,50,cream,ital);
  line(437,282,858,282,cream,1,.4);
  double zoom=arrive(u/.8);
  for(int j=0;j<4;j++){
    const char* glyphs[]={"再","加","一","个"};double v=arrive((u+.2-j*.39)/.54);
    text(glyphs[j],120+j*226,531+95*(1-v),224,cream,han,0,v);}
  if(u>=2){
    double show=arrive((u-2)/.53);text("ZERO",135,765,145,red,heavy,0,show,529);
    for(int i=0;i<6;i++){double x=721+i*36;box(x,712,18,104,i<int(u*2-3)?red:0x3a2b26,.91);}
  }
  if(u>3.76){double v=arrive((u-3.76)*3.4);text("零",1390,524,183,cream,han,.5,v);}
  text("VENDING-BENCH  2     /     ASTRA",138,903,25,cream,mono,0,zoom*.78);
}
void plate(int i,double t){
  const double tempos[]={122,124,120};
  const char* names[]={"A    VOXEL REVOLUTION","B    BRAIN DANCE","C    GALACTIC RAP"};
  double b=t*tempos[i]/60;
  bool paper=b>=8&&b<16;
  int base=paper?0xf7f0e2:0x0b090b,k=paper?ink:cream;
  box(0,0,W,H,base);
  push();
  if(b<8)specimen(b);else if(paper)pricing(b);else if(b<24)sold(b);else title(b);
  pop();
  // Readable, non-diegetic A/B/C strip outside the principal type.
  box(0,0,W,107,base,.97);box(0,968,W,112,base,.97);
  text(names[i],83,63,31,k,mono);
  text("GPT-6.2  ASTRA     /     模拟经营",1833,63,25,k,han,1);
  line(84,107,1836,107,k,1.3,.45);
  for(int j=0;j<32;j++)box(735+j*14,54+(j%4?6:0),6,j%4?9:18,j<=b?(paper?darkred:red):k,j<=b?1:.25);
  line(84,968,1836,968,k,1.2,.5);
  box(84,966,1752*sat(b/32),4,paper?darkred:red);
  text("KEVIN MACLEOD    /    INCOMPETECH.COM    /    CC BY 4.0    /    EXCERPT",84,1016,19,k,mono,0,.8);
  text(to_string(int(tempos[i]))+" BPM     •     0"+to_string(i+1)+" / 03",1836,1016,22,k,mono,1);
  box(0,0,W,H,ink,ease(31.45,32,b));
}
using Pixels=vector<unsigned char>;
// One 4-tap shutter then additive 1/8 blur, contrast falloff and seeded grain.
Pixels frame(int f){
  Pixels pixels(N*4),out(N*4);
  vector<unsigned short> sums(N*4,0);
  c=CGBitmapContextCreate(pixels.data(),W,H,8,W*4,cs,CGBitmapInfo(kCGImageAlphaPremultipliedLast)|kCGBitmapByteOrder32Big);
  if(!c)abort();
  CGContextTranslateCTM(c,0,H);CGContextScaleCTM(c,1,-1);
  CGContextSetLineJoin(c,kCGLineJoinRound);
  for(int sample=0;sample<4;sample++){
    double t=(f%480+sample*.05)/30.;
    plate(f/480,t);CGContextFlush(c);
    for(int j=0;j<N*4;j++)sums[j]+=pixels[j];
  }
  CGContextRelease(c);
  constexpr int w=W/8,h=H/8;
  vector<float> glow(w*h*3,0),tmp(w*h*3);
  for(int j=0;j<N;j++){
    int z=3*((j/W/8)*w+(j%W)/8);
    for(int q=0;q<3;q++)glow[z+q]+=max(0,(int)sums[4*j+q]-560)/256.f;}
  for(int step:{1,2,4}){
    for(int y=0;y<h;y++)for(int x=0;x<w;x++)for(int ch=0;ch<3;ch++){
      int ix=3*(y*w+x)+ch;
      tmp[ix]=(2*glow[ix]+glow[ix-3*min(x,step)]+glow[ix+3*min(w-1-x,step)])*.25f;}
    for(int y=0;y<h;y++)for(int x=0;x<w*3;x++){
      int ix=y*w*3+x;
      glow[ix]=(2*tmp[ix]+tmp[ix-3*w*min(y,step)]+tmp[ix+3*w*min(h-1-y,step)])*.25f;}}
  bool paper=(f%480)*array<int,3>{122,124,120}[f/480]/1800.>=8 &&
    (f%480)*array<int,3>{122,124,120}[f/480]/1800.<16;
  for(int y=0;y<H;y++)for(int x=0;x<W;x++){
    int j=y*W+x,z=3*(y/8*w+x/8);
    float a=(x-960)/960.f,b=(y-540)/540.f;
    float fall=1-(a*a+b*b)*(paper?.035f:.089f);
    float grain=(rnd(f*147583u+j)-.5)*9;
    for(int q=0;q<3;q++)out[4*j+q]=(unsigned char)clamp(sums[4*j+q]*.25f*fall+grain+glow[z+q]*(paper?.02f:q==0?.27f:.15f),0.f,255.f);
    out[4*j+3]=255;}
  return out;}
int main(int argc,char**argv){
  int start=argc>1?atoi(argv[1]):0, n=argc>2?atoi(argv[2]):1440;
  if(start<0||n<1||start+n>1440)return 2;
  const int workers=5;
  vector<future<Pixels>> queue(workers);
  for(int j=0;j<n+workers;j++){
    auto &v=queue[j%workers];
    if(j>=workers){
      auto data=v.get();if(fwrite(data.data(),1,data.size(),stdout)!=data.size())return 3;}
    if(j<n)v=async(launch::async,frame,start+j);}
}
