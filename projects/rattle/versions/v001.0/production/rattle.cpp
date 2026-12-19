// Rattle. Geometry in 1920 by 1080 points, rendered at native density.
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
#include <arm_neon.h>
#include <condition_variable>
#include <mutex>
#include <thread>
#ifndef PIXEL_SCALE
#define PIXEL_SCALE 2
#endif
constexpr int W=1920,H=1080,PX=PIXEL_SCALE,PW=W*PX,PH=H*PX,N=PW*PH;
constexpr int samples=2;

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

#include "timeline.hpp"
constexpr int totalFrames=3300;
constexpr int paper=0xfffdfa,white=0xffffff,black=0x241e1b,orange=0xff540a,blood=0xd53700,peach=0xffc59a,soft=0xffeadc,smoke=0x786c63;
const char *sans="HelveticaNeue-Bold",*cnRegular="PingFangSC-Medium",*num="AvenirNext-Bold";
double mix(double a,double b,double f){return a+f*(b-a);}
int tint(int a,int b,double f){
 int o=0;for(int i=0;i<24;i+=8)o+=int(mix((a>>i)&255,(b>>i)&255,sat(f))+.5)<<i;return o;}
void grad(P a,P b,int k,int j,double opacity=1){
 CGFloat v[8]={};int n=0;for(auto color:{k,j}){
 for(int shift:{16,8,0}) v[n++]=((color>>shift)&255)/255.;v[n++]=opacity;}
 auto g=CGGradientCreateWithColorComponents(cs,v,nullptr,2);
 CGContextDrawLinearGradient(c,g,a,b,kCGGradientDrawsBeforeStartLocation|kCGGradientDrawsAfterEndLocation);CGGradientRelease(g);}
void pill(double x,double y,double w,double h,double r,int col,double a=1,int end=-1,double stroke=0){
 push();auto path=CGPathCreateWithRoundedRect(CGRectMake(x,y,w,h),r,r,0);CGContextAddPath(c,path);CGPathRelease(path);
 if(stroke){pen(col,stroke,a);CGContextStrokePath(c);}
 else if(end>=0){CGContextClip(c);grad({x,y},{x+w*.65,y+h},col,end,a);}
 else{fill(col,a);CGContextFillPath(c);}pop();}
void arc(double x,double y,double r,double a,double b,int color,double weight,double alpha=1){
 pen(color,weight,alpha);CGContextBeginPath(c);CGContextAddArc(c,x,y,r,a,b,0);CGContextStrokePath(c);}
void disc(double x,double y,double r,int col,double a=1){oval(x,y,r,r,col,0,a);}
void spark(double x,double y,double r,int k,double rot=0){
 push(x,y,rot);fill(k);CGContextMoveToPoint(c,0,-r);
 for(int i=0;i<4;i++){CGContextAddCurveToPoint(c,0,-.25*r,.25*r,0,r,0);CGContextRotateCTM(c,M_PI_2);}
 CGContextFillPath(c);pop();}
void badge(double x,double y,double s,bool yes,double u=1,int col=orange,int front=white){
 if(u<=0)return;
 push(x,y,-.22*(1-u),s*(1+.17*sin(M_PI*u))*u);disc(0,0,50,col);
 CGContextSetLineCap(c,kCGLineCapRound);
 if(yes)poly({{-23,0},{-7,16},{23,-17}},front,10);
 else for(int d:{-1,1})line(-16,-16*d,16,16*d,front,10);
 pop();}
double in(double t,double delay=0,double d=.65){return arrive((t-delay)/d);}
double jump(double t){return t<0?0:exp(-t*7)*sin(16*t);}
void textIn(string txt,double x,double y,double sz,double t,int k=black,const char*face=han,double align=0){
 auto f=in(t);push(x,y);CGContextClipToRect(c,CGRectMake(-2100,-sz*.59,4200,sz*1.22));
 text(txt,0,sz*1.2*(1-f),sz,k,face,align);pop();}
void brand(double t,bool alt){
 int k=alt?white:black,h=alt?white:orange;
 push(104,84,-.0);for(int i=0;i<3;i++){double x=14*i;poly({{x-16,14},{x-4,-14},{x+5,-14},{x-7,14}},h,0);}pop();
 text("Rattle",158,82,37,k,sans);
 string ch=t<4.45?"RESEARCH PREVIEW":t<10.45?"PROOF":t<18.15?"BENCHMARK":t<25.15?"OPTIMIZATION":t<46.15?"EXPERIMENT   /   01":"EXPERIMENT   /   02";
 text(ch,1824,83,22,k,mono,1,.83);
 for(int i=0;i<5;i++)disc(1735+21*i,990,5,i<=int(t/11)?h:k,i<=int(t/11)?1:.13);
}
void field(double t,bool alt){
 box(0,0,W,H,alt?orange:paper);
 if(alt){glow(1470+160*cos(t),320,960,0xffb127,.8);glow(270,880,1020,0xdf2400,.51);}
 else {glow(1540+100*sin(.7*t),475,810,0xffbe8a,.23);glow(180,880,560,0xffd2b0,.16);}
 for(int j=0;j<13;j++)for(int i=0;i<25;i++)
  disc(96+72*i,108+72*j,1.42,alt?white:blood,.115*ease(400,960,hypot(96+72*i-960,108+72*j-540)));
}
void subtitles(double t,bool alt){
 for(const auto&s:captions)if(t>=s.a&&t<s.b){
 double f=in(t,s.a,.15);double w=type(s.txt,cnRegular,44).bounds.size.width;
 text(s.txt,960,987+7*(1-f),44,alt?white:black,cnRegular,.5,f);
 for(double d:{-1.,1.})box(960+d*(w*.5+30)-6,984,12,6,alt?white:orange,f);}}
void planet(double x,double y,double r,int color=orange){
 push(x,y);CGContextAddEllipseInRect(c,CGRectMake(-r,-r,2*r,2*r));CGContextClip(c);
 grad({-r*.65,-r*.72},{.4*r,.93*r},tint(color,white,.74),tint(color,blood,.65));glow(-.31*r,-.38*r,r*.76,white,.75);pop();}
// A whorl of folded, independently rotating paper fins. Projection, painter order and lighting are tied to the same angle.
void iris(double t,double scale){
 push(1370,518+sin(t*2.2)*13,-.25+.16*t,scale);
 glow(-48,65,415,0xf34b00,.21);
 const int count=38;
 double open=.74+.26*in(t,0,1.2),turn=.62*t-.84*(1-in(t));
 for(int i=0;i<2;i++){
 push(0,0,t*.15+i*2.1);oval(0,0,401+i*34,401+i*34,orange,1.5,.32);
 disc(401+i*34,0,5+i*2,orange);pop();}
 for(int i=0;i<count;i++){
 double a=tau*i/count,tilt=.47*sin(3*a+turn)+.5;
 push(0,0,a);
 double r=116+35*tilt,b=305*open+52*tilt;
 double phi=.67+.36*tilt+.23*sin(turn+a),dx=cos(phi),dy=sin(phi);
 P A={r,0},B={b*dx,b*dy},C={B.x-54*dy,B.y+54*dx},D={r-18,30};
 push();CGContextMoveToPoint(c,A.x,A.y);CGContextAddCurveToPoint(c,r+96,-14,B.x+105,B.y-92,B.x,B.y);
 CGContextAddLineToPoint(c,C.x,C.y);CGContextAddCurveToPoint(c,C.x+68,C.y-108,r+93,18,D.x,D.y);CGContextClosePath(c);CGContextClip(c);
 grad(A,B,tint(0xa72300,orange,tilt),tint(0xff5800,0xffc347,tilt));pop();
 pen(0xfff3cf,2,.7);CGContextMoveToPoint(c,A.x,A.y);CGContextAddCurveToPoint(c,r+96,-14,B.x+105,B.y-92,B.x,B.y);CGContextStrokePath(c);
 pop();}
 spark(0,0,85+14*sin(t*3),orange,-.42*t);pop();
}
void opening(double t){
 double z=ease(4,4.48,t);
 push(-900*z,0);
 textIn("ANTHROPIC",132,268,34,t+.5,blood,mono);
 textIn("Rattle",120,480,277,t+.38,black,sans);
 textIn("一门新的编程语言",132,704,72,t+.27);
 double f=in(t,.25,1.3);box(130,614,740*f,3,orange);disc(130+740*f,615,7,orange);
 if(t>2.2)textIn("开源研究预览    /    2026.12",136,816,28,t-2.2,smoke,cnRegular);
 pop();
 iris(t,(.72+.28*in(t)+.03*jump(t-.38))*(1+z*1.6));
 planet(990+12*sin(t*2),272+30*cos(t*1.5),26);spark(1750,773,41,orange,t);
}
void sheet(double x,double y,double angle,int front,int back,double t,bool proof){
 push(x,y,angle,.83+.17*in(t));for(int i=9;i>0;i--)pill(-184+i, -222+2*i,380,452,31,0x9d3d00,.012);
 pill(-190,-226,380,452,31,front,1,back);pill(-190,-226,380,452,31,proof?peach:white,.88,-1,2);
 int k=proof?blood:white;
 text(proof?"PROOF":"CODE",-145,-167,27,k,mono);
 for(int i=0;i<3;i++)disc(94+i*21,-168,5,k,.68);
 if(!proof){
 text("</>",0,-35,112,white,sans,.5);
 for(int i=0;i<4;i++){double w=(i==2?145:255-i*14)*in(t,i*.11);if(w>8)pill(-134+(i%3)*13,75+i*29,w,10,5,white,.83);}
 }else{
 text("∀ x",0,-46,97,black,"TimesNewRomanPS-ItalicMT",.5);
 for(int i=0;i<3;i++){double u=in(t,1.63+i*.58,.45);badge(-130,60+i*49,.29,true,u);if(u>.08)pill(-95,55+i*49,175*u,10,5,smoke,.4);}
 }
 pop();}
void proof(double t){
 double d=t-4.45;
 push(-220*ease(10,10.45,t),0);
 textIn("形式化",130,379,154,d,black);
 textIn("验证",130,573,160,d-.14,orange);textIn("Formal verification",136,766,51,d-.4,smoke,sans);
 pop();
 double m=ease(6.95,7.9,t);
 push(1325,508,0,1-.08*ease(9.4,10.4,t));
 for(int i=0;i<3;i++){push(0,0,.16*t+.65*i);oval(0,0,445,230,orange,2,.23);disc(445,0,6,orange);pop();}
 sheet(-143,-22+16*sin(t*2)+740*(1-in(d)), -.23-.035*sin(t*1.7),0xff8d21,0xf13800,d,false);
 sheet(140,42+15*cos(t*2)+770*(1-in(d,.19)),.18-.095*m,white,0xfff2e6,d-.2,true);
 double u=in(t,8.39,.32);badge(291,242,1.76,true,u);
 if(u>0)for(int j=0;j<9;j++){push(291,242,j*tau/9);line(112,0,112+25*sin(M_PI*u),0,orange,5,1-u);pop();}
 spark(230,-259,46,orange,.7*d);
 pop();
}
void gauge(double t){
 double u=t-10.45;
 push(960,628,0,.86+.14*in(u));
 for(int i=0;i<61;i++){push(0,0,(-1.08+i*.0194)*M_PI);line(478,0,(i%5?513:533),0,white,i%5?3:7,.76);pop();}
 double a=-M_PI+.01+(2.94+.07*sin(10*u))*ease(.5,2.37,u);
 arc(0,0,445,-M_PI,a,white,14);
 push(0,0,a);poly({{-45,-29},{421,0},{-45,29}},white,0);pop();
 disc(0,0,50,white);disc(0,0,25,orange);
 textIn("跑得有多快？",0,164,95,u,white,han,.5);
 pop();}
void graph(double t){
 double u=t-13.15;
 textIn("整文件解压速度",139,235,89,u);textIn("吞吐量对比",1770,254,36,u,smoke,cnRegular,1);
 double p=in(u,.28,.94),q=ease(1.16,3.39,u);
 for(int i=0;i<=15;i++)line(143+i*80,335,143+i*80,750,black,1,.085);
 for(int i=0;i<2;i++){
 double y=362+i*213;double w=800*(i?1.51*q:p);
 text(i?"Rattle":"libdeflate",143,y,47,i?blood:black,sans);
 if(w>4){pill(143,y+45,w,96,min(16.,w/2),i?0xff902a:0x8f8884,1,i?0xff4400:0x302c29);
 push();CGContextClipToRect(c,CGRectMake(143,y+46,w-2,94));for(int j=-2;j<40;j++){double x=151+36*j+fmod(u*70,36);line(x,y+141,x+40,y+45,white,2,.22);}pop();}
 if(i==0)text("1.00×",982,455,52,black,num,0,p);
 }
 double z=ease(2.9,3.46,u);
 if(z>0){push(1562,604,0,.83+.17*z+.05*jump(u-3.36));fade(z);
 text("1.51",0,0,171,orange,sans,.5);text("倍",0,128,61,black,han,.5);pop();}
 text("AMD EPYC 9R45    /    42 个文件    /    预热进程    /    zlib 格式",143,834,29,smoke,cnRegular);
 text("Anthropic  ·  初步测试",1771,834,28,smoke,cnRegular,1);
}


void route(double t){
 double u=t-18.15;
 double cut=ease(4.55,5.6,u);
 textIn(u<2.55?"AI 提速了。":u<4.95?"更好的算法？":"少干了点活？",960,260,116,u<2.55?u:u<4.95?u-2.55:u-4.95,white,han,.5);
 auto point=[](double v,double m)->P{return {256+1408*v,605+148*(1-m)*sin(tau*2*v)*sin(M_PI*v)};};
 for(int j=0;j<=108;j++){auto a=point(j/108.,0);disc(a.x,a.y,4,white,.57);}
 auto head=sat((u-.12)/4.95);auto trail=point(head,cut);
 for(int j=0;j<135;j++){auto a=point(j/135.*head,cut),b=point((j+1)/135.*head,cut);line(a.x,a.y,b.x,b.y,white,11,.95);}
 for(int j=0;j<=4;j++){auto a=point(j*.25,0);disc(a.x,a.y,19,white);disc(a.x,a.y,10,orange);}
 double x=mix(trail.x,1150.,cut),y=trail.y+112*cut;
 push(x,y,0,.9+.1*sin(3*u));
 for(int i=4;i>0;i--)line(-47-i*33,-20+i*6,-92-i*39,-20+i*6,white,4,.65*head*(1-cut));
 if(cut<.85){disc(0,0,61,white);poly({{-14,-24},{21,0},{-14,24}},orange,11);}
 pop();
 if(cut>.14){double z=ease(.14,1,cut);push(960,596,0,z);disc(0,0,102,white);text("?",0,0,142,orange,sans,.5);pop();}
 for(int i=0;i<5;i++){double f=fmod(u*1.1+.28*i,1.);double x=220+1500*f;line(x,828+i*13,x+80+i*24,828+i*13,white,2,.28*sin(M_PI*f));}
}
// Tiles have a cast shadow, rolled edge, and a high-key printed face.
void tile(double x,double y,int n,double s=1,double tilt=0,double mark=0,double lift=0){
 if(s<.002)return;
 push(x,y,tilt,s);
 for(int i=12;i>0;i-=2)pill(-106+i*.14, -97+15+i*1.6+lift*.17,212+i*.94,226+i*.5,33,0x912600,.025);
 int top=n==3?0xff992c:0xffffff,bot=n==3?0xff4907:0xffede0;
 for(int i=14;i>=2;i-=3)pill(-110,-115+i,220,230,35,n==3?0xb43100:0xe4bca1,1,n==3?0xe84a00:0xe7b28c);
 pill(-110,-115,220,230,35,tint(top,0xffd672,.4*mark),1,tint(bot,0xff6b17,mark*.45));
 pill(-109,-114,218,228,34,white,.76,-1,2);
 if(n!=3)pill(-110,-115,220,230,35,0xe6a780,.65,-1,2);
 text(to_string(n),0,-2,168,n==3?white:black,num,.5);
 for(int i=0;i<n;i++)disc(12*i-6*(n-1),88,2.7,n==3?white:blood,.84);
 if(mark>.02)pill(-120,-125,240,264,45,orange,mark,-1,5);
 pop();
}
void square(double x,double y,double r,int color,double opacity){
 push(x,y);CGFloat a[]={9,12};CGContextSetLineDash(c,0,a,2);
 pill(-r,-r,r*2,r*2,31,color,opacity,-1,3);pop();}
void compare(double x,double y,double u){
 if(u<=0)return;
 push(x,y,0,u);poly({{20,-24},{-20,-4},{20,15}},blood,6);line(-20,31,20,31,blood,6);pop();
}
void verdict(double t,double at,string label,bool ok){
 if(t<at)return;
 double f=ease(0,.24,t-at);
 push(960,813,0,f+.16*jump(t-at));if(f>0){
 int c=ok?orange:black;
 double w=type(label,han,56).bounds.size.width;
 badge(-w/2-19,0,.69,ok,1,c);text(label,40,0,56,c,han,.5);}
 pop();}
void sorting(double t){
 const double step=344;
 auto slot=[](double i){return 444+i*344;};
 double u=t-25.15;
 if(t<28.42){
 textIn("从小到大排列",960,259,92,u,black,han,.5);
 for(int i=0;i<4;i++){
 double x=slot(i);square(x,548,114,orange,.45*in(u,.08*i));
 double f=t-array<double,4>{26.02,26.4,26.7,27.07}[i];
 if(f>-.21)tile(x,548+370*(1-in(f,-.21,.25))-18*jump(f),array<int,4>{3,1,3,2}[i],in(f,-.21,.23),.26*(1-in(f,-.21,.25)));
 }
 double v=in(t,27.15);line(441,802,441+1026*v,802,orange,5);
 if(v>0)poly({{409+1026*v,782},{441+1026*v,802},{409+1026*v,822}},orange,6);
 return;
 }
 if(t<46.15){
 double d=t-28.42;
 if(t<30.07){textIn("请你当检查员",960,252,88,d,black,han,.5);}
 else {textIn("规则 01",960,154,36,t-30.07,blood,han,.5);textIn("从左往右，数字不能变小",960,257,76,t-30.07,black,han,.5);}
 double erase=ease(37.03,37.56,t);
 auto a=ease(30.26,30.99,t),b=ease(31.03,31.76,t),cc=ease(31.8,32.62,t);
 // Physical tile identities are stable for all three adjacent swaps.
 double loc[4]={a+cc,1-a,2+b,3-b-cc};
 double off[4]={-sin(M_PI*a)-sin(M_PI*cc),sin(M_PI*a),-sin(M_PI*b),sin(M_PI*b)+sin(M_PI*cc)};
 for(int i=0;i<4;i++){
 double x=slot(loc[i]),y=548+124*off[i];
 int n=array<int,4>{3,1,3,2}[i];
 bool removed=i==2;
 double z=removed?erase:ease(42.03+.19*(2-loc[i]),42.41+.19*(2-loc[i]),t);
 if(z>0){
   square(x,548,112,orange,z*.45);
   if(z<1)for(int j=0;j<22;j++){
   double w=(rnd(150*i+j)-.5)*220,yy=-94+200*rnd(7*j+57);
   push(x+w+134*z,535+yy-130*z+134*z*z,6*z+j);
   box(-6,-8,12,16,j%2?orange:0xffaa57,sin(M_PI*z));pop();}
 }
 double when=loc[i]<.5?33.07:loc[i]<1.5?33.72:loc[i]<2.5?34.36:35.14;
 if(t>37.6)when=loc[i]<.5?38.3:loc[i]<1.5?39.1:39.82;
 double mark=ease(-.1,.05,t-when)*(1-ease(.2,.52,t-when));
 tile(x+68*z,y-26*mark-62*z,n,(1-z)*(1+.075*mark),off[i]*.075+z*.32,mark,abs(114*off[i]));
 }
 if(t<30.24){
 double f=in(d),x=330+1240*ease(.05,1.73,d);
 push(x,517,-.66+.48*ease(0,1.7,d),max(.001,f));
 line(0,120,0,285,black,40);line(0,163,0,287,orange,44);
 disc(0,0,135,white,.31);oval(0,0,137,137,black,17);arc(0,0,118,3.55,4.52,white,9);pop();}
 for(int i=0;i<3;i++){
 double start=t<37.65?array<double,3>{33.61,34.27,35.07}[i]:array<double,3>{39.02,39.72,100}[i];
 double f=in(t,start,.23)*(1-(i==2?erase:ease(42.03,42.39,t)));
 if(t>36.65&&t<38.22)f*=1-ease(36.65,36.94,t);
 compare(slot(i+.5),537,f);}
 if(t<36.73) verdict(t,36.01,"通过",true);
 else if(t<41.45)verdict(t,40.57,"也通过",true);
 else verdict(t,43.3,"还是通过！",true);
 if(t>=43.25){
 double p=in(t,43.25,.33);push(960,535,0,.9+.1*p);fade(p);pill(-192,-90,384,180,28,paper);text("[  ]",0,0,117,black,mono,.5);pop();}
 return;}
 // The duplicate three is deliberately retained. The blank output still passes rule one.
 double d=t-46.15,h=ease(51.57,52.24,t);
 textIn("规则 02",960,154,36,d,blood,han,.5);
 textIn("每个数出现的次数不变",960,257,78,d-.13,black,han,.5);
 double sc=.82;
 for(int i=0;i<4;i++){
 int n=array<int,4>{3,1,3,2}[i];
 double x=slot(i);double move=ease(49.73,50.71,t);
 int j=array<int,4>{2,0,3,1}[i];double target=mix(x,slot(j),move);
 double delta=(n==3?-1:1)*119*sin(move*M_PI);
 if(t>51.57)square(slot(i),541,102,orange,.53*h);
 double appear=in(d,.48+.094*i,.36);
 tile(target,548+delta+140*(1-appear)-122*h,n,sc*appear*(1-h),.12*(1-appear),n==3?ease(48.67,49.01,t)*(1-ease(49.4,49.85,t)):0);
 }
 if(t<51.66){
 double f=in(t,47.56,.43);text("3",855,814,72,orange,num,.5,f);text("出现了两次",1021,817,49,black,han,.5,f);
 }
 else{
 text("[  ]",960,530,112,black,mono,.5,h);
 verdict(t,52.47,"缺少数字，无法通过",false);
 }
}
void plate(double t){
 bool alt=(t>=10.45&&t<13.15)||(t>=18.15&&t<25.15);
 field(t,alt);
 if(t<4.45)opening(t);else if(t<10.45)proof(t);else if(t<13.15)gauge(t);else if(t<18.15)graph(t);else if(t<25.15)route(t);else sorting(t);
 brand(t,alt);subtitles(t,alt);
 for(double at:{4.45,10.45,13.15,18.15,25.15,46.15}){
 double p=ease(at-.29,at+.29,t);
 if(p>0&&p<1){
 double x=-2610+p*4700;
 push(x,0,-.24);box(-22,-660,2440,2350,peach);box(0,-660,2390,2350,at==4.45||at==46.15?orange:white);box(147,-660,23,2350,0xffb571);pop();}}
}
using Pixels=vector<unsigned char>;
struct Exposure{
 Pixels data=Pixels(N*4); CGContextRef ctx;
 Exposure(){ctx=CGBitmapContextCreate(data.data(),PW,PH,8,PW*4,cs,CGBitmapInfo(kCGImageAlphaPremultipliedLast)|kCGBitmapByteOrder32Big);
 if(!ctx)abort();CGContextTranslateCTM(ctx,0,PH);CGContextScaleCTM(ctx,PX,-PX);CGContextSetLineJoin(ctx,kCGLineJoinRound);}
 ~Exposure(){CGContextRelease(ctx);}
};
struct Studio{
 Exposure layers[2];
 void frame(int f,Pixels &out){
 for(int i=0;i<2;i++){c=layers[i].ctx;plate((f+i*.10)/60.);CGContextFlush(c);}
 for(int i=0;i<N*4;i+=16)vst1q_u8(out.data()+i,vrhaddq_u8(vld1q_u8(layers[0].data.data()+i),vld1q_u8(layers[1].data.data()+i)));}
};

struct Slot{Pixels pixels=Pixels(N*4);mutex m;condition_variable cv;bool ready=false;};
int main(int argc,char**argv){
  int start=argc>1?atoi(argv[1]):0, n=argc>2?atoi(argv[2]):totalFrames;
  if(start<0||n<1||start+n>totalFrames)return 2;
  const int workers=min(n,5);
  vector<Slot> slots(workers);
  vector<thread> threads;
  for(int w=0;w<workers;w++)threads.emplace_back([&,w]{
    Studio studio;
    auto &s=slots[w];
    for(int j=w;j<n;j+=workers){
      unique_lock<mutex> lock(s.m);s.cv.wait(lock,[&]{return !s.ready;});
      studio.frame(start+j,s.pixels);s.ready=true;lock.unlock();s.cv.notify_one();}
  });
  for(int j=0;j<n;j++){
    auto &s=slots[j%workers];unique_lock<mutex> lock(s.m);s.cv.wait(lock,[&]{return s.ready;});
    if(fwrite(s.pixels.data(),1,s.pixels.size(),stdout)!=s.pixels.size())_Exit(3);
    s.ready=false;lock.unlock();s.cv.notify_one();
    if(n==totalFrames&&j%600==599)fprintf(stderr,"frame %d / %d\n",j+1,totalFrames);
  }
  for(auto &t:threads)t.join();
}
