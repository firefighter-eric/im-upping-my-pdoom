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
constexpr int W=1920,H=1080,PW=1280,PH=720,N=PW*PH;
constexpr double PX=2./3.;
constexpr int samples=4;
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
constexpr int totalFrames=2070;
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

constexpr int bone=0xfff8eb, coral=0xff4a05, tar=0x201f1d, steel=0xc5c2b9, pale=0xf3efe6, rust=0xbd3403;
const char* fat="HelveticaNeue-CondensedBlack",*tech="Menlo-Bold";
double fract(double a){return a-floor(a);}
double kick(double t){return exp(-fract(t*2)*6);}
void hatch(double x,double y,double w,double h,int k,double gap=10,double alpha=1){
 push();CGContextClipToRect(c,CGRectMake(x,y,w,h));
 pen(k,1.5,alpha);for(double a=x-h;a<x+w;a+=gap){CGContextMoveToPoint(c,a,y+h);CGContextAddLineToPoint(c,a+h,y);}CGContextStrokePath(c);pop();}
void path(const vector<P>&v,int k,double w=2,double a=1){CGContextAddLines(c,v.data(),v.size());pen(k,w,a);CGContextStrokePath(c);}
void reg(double x,double y,int col=tar,double r=12){
 line(x-r,y,x+r,y,col,1.6);line(x,y-r,x,y+r,col,1.6);disc(x,y,3,col);}
void screw(double x,double y,double r,int col=tar){
 disc(x,y,r+1,col);disc(x,y,r*.8,pale);line(x-r*.55,y+r*.48,x+r*.55,y-r*.48,col,2);}
void cog(double x,double y,double r,double rot,int n,int col,int center){
 push(x,y,rot);vector<P> teeth;
 for(int i=0;i<n*4;i++){double a=tau*i/(4*n);double b=r*((i%4==1||i%4==2)?1.:.88);teeth.push_back({cos(a)*b,sin(a)*b});}
 poly(teeth,col,0);disc(0,0,.76*r,center);oval(0,0,.7*r,.7*r,col,2);
 for(int i=0;i<6;i++){push(0,0,i*tau/6);box(-.052*r,-.8*r,.104*r,.8*r,col);disc(r*.46,r*.21,.052*r,col);pop();}
 disc(0,0,.26*r,col);screw(0,0,.12*r,center);pop();}
void bands(double t,int fg=tar,double op=.11){
 for(int i=0;i<20;i++){double x=(i+.5)*98+fmod(18*t,98)-98;
 line(x,0,x,H,fg,1,op);if(i%4==0)for(int y=100;y<1040;y+=200)reg(x,y,fg,4);}
 for(int j=0;j<=10;j++)line(0,100*j,W,100*j,fg,1,op);}
void blast(double x,double y,double u,double r,int col,int count=65){
 if(u<0||u>1)return;
 push(x,y);for(int j=1;j<=count;j++){double a=tau*rnd(j*101),d=r*(.16+.84*rnd(j))*arrive(u);
 double v=d*(.45+.55*u);line(cos(a)*v,sin(a)*v,cos(a)*d,sin(a)*d,col,1+4*rnd(8*j),1-u);}
 pop();}
void wire(double x,double y,double x2,double y2,int col,double w=2,double a=1,double bow=0){
 pen(col,w,a);CGContextMoveToPoint(c,x,y);CGContextAddCurveToPoint(c,(x+x2)*.5+bow,y,(x+x2)*.5-bow,y2,x2,y2);CGContextStrokePath(c);}
void outlineType(string s,double x,double y,double sz,int k,double a=1,double width=2,const char*f=fat,double align=.5){
 push();CGContextSetTextDrawingMode(c,kCGTextStroke);pen(k,width,a);text(s,x,y,sz,k,f,align);pop();}
void tag(string s,double x,double y,int k=tar,int b=paper,int size=22){
 auto width=type(s,tech,size).bounds.size.width;box(x,y-23,width+32,46,k);text(s,x+16,y,size,b,tech);}
void gaugeMarks(double r,double a,double b,int count,int k,double len,double opacity=1){
 for(int i=0;i<count;i++){
 double v=mix(a,b,double(i)/count),l=r-(i%10==0?len:i%5==0?len*.62:len*.32);
 line(r*cos(v),r*sin(v),l*cos(v),l*sin(v),k,i%5==0?3.:1.5,opacity);}}
void dialText(string s,double r,double a,int size,int col,double step){
 for(int i=0;i<s.size();i++)if(s[i]!=' '){push(0,0,a+step*i);text(s.substr(i,1),0,-r,size,col,tech,.5);pop();}}
void flash(P p,double r,int k=orange){
 glow(p.x,p.y,r*3,k,.55);disc(p.x,p.y,r*.35,k);spark(p.x,p.y,r,white);}
void chapter(double t,int alt){
 int k=alt?white:tar;
 int ch=t<5.21?0:t<9.47?1:t<15.7?2:t<22.15?3:t<29.22?4:t<41.46?5:t<52.86?6:t<60.95?7:8;
 string labels[]={"RATTLE","VERIFICATION","THROUGHPUT","OPTIMIZATION","DECOMPRESS","COPY","BOUNDARY","PROOF","RATTLE"};

 box(0,0,1920,73,alt?coral:paper,.97);
 if(t>=22.15&&t<55.21)text("原理演示",824,34,30,k,han,.5);
 for(int i=0;i<4;i++)poly({{62.+12*i,49},{72.+12*i,23},{80.+12*i,23},{70.+12*i,49}},alt?white:coral,0);
 text("RATTLE    /    FIG. 0"+to_string(ch+1)+"   "+labels[ch],138,35,23,k,tech);
 for(int j=0;j<110;j++){
 double x=1012+j*6.1;box(x,30-(j%8==0?7:0),2,j%8==0?24:13,k,.28);}
 box(1012,26,665*t/69.,15,alt?white:coral);
 char tc[32];snprintf(tc,32,"%02d:%02d / 01:09",int(t)/60,int(t)%60);text(tc,1856,35,23,k,tech,1);
 line(62,71,1854,71,k,1.5,.61);
}
void voice(double t){
 for(auto& a:captions)if(t>=a.a&&t<a.b){
 double w=type(a.txt,han,47).bounds.size.width;
 double m=in(t,a.a,.12);push(960,986+8*(1-m));fade(m);
 box(-w*.5-30,-43,w+60,84,paper);box(-w*.5-32,-43,9,84,coral);text(a.txt,0,0,47,tar,han,.5);pop();}}
// Orthographic exploded stack. Every plate has its own height and the same rotating axes.
void chip(double t){
 double lift=ease(.37,2.12,t)*(1-ease(3.34,3.96,t));
 double tilt=.49+.15*sin(.98*t),zoom=ease(3.94,4.45,t);
 push(1376-376*zoom,518+27*lift+210*zoom,-.08+.11*t,.944+2.8*zoom+.05*exp(-t*3));
 for(int i=0;i<3;i++){
 push(0,0,t*(i==1?.39:-.23));
 oval(0,0,401+38*i,401+38*i,tar,1.3,.45);gaugeMarks(401+38*i,0,tau,120,tar,16,.34);arc(0,0,402+38*i,.4,.4+.7*i,coral,6);pop();}
 for(int i=0;i<4;i++){push(0,0,i*M_PI_2);line(310,0,587,0,tar,2,.48);reg(481,0);pop();}
 double angle=-.64+.43*t;
 for(int i=0;i<4;i++){
 double a=angle+M_PI*.25+i*M_PI_2;
 double x=378*cos(a),y=tilt*378*sin(a)+139;
 line(x,y,x,y-458*lift-150,tar,1.8,.42);
 }
 for(int i=0;i<4;i++){
 double y=107+89*lift-i*(44+101*lift);
 for(int j=1;j>=0;j--){
 push(0,y+28*j);CGContextScaleCTM(c,1,tilt);CGContextRotateCTM(c,angle);
 int col=j?tar:i==3?coral:i==1?tar:bone,fg=col==bone?tar:white;
 box(-288,-288,576,576,col);rect(-288,-288,576,576,tar,3);
 if(!j){
 rect(-273,-273,546,546,fg,2);
 for(int d=0;d<4;d++){
 push(0,0,d*M_PI_2);screw(-252,-252,11);
 for(int q=-13;q<=13;q++){
 double x=16*q;box(x-4,-316,9,36,i==3?tar:coral);rect(x-4,-316,9,36,tar,1.5);
 if(i<3){double a=x*.61,b=-125-10*(q%4);path({{x,-271},{x,-242},{a,b-22},{a,b}},fg,1.7,.92);disc(a,b,3,fg);}
 else {box(x,-271,4,12+11*(q%3==0),white);}}
 pop();}
 if(i<3){box(-109,-109,218,218,i==2?coral:tar);rect(-119,-119,238,238,fg,3);
 for(int k=0;k<8;k++)for(int b=0;b<8;b++)box(-99+25*k,-99+25*b,21,21,b%3==1?orange:white,.4+.45*sin(t*4+b*.4+k));}
 else{
 text("R",0,-17,434,white,fat,.5);text("R A T T L E   /   0 1",0,202,21,white,tech,.5);
 hatch(-221,-225,66,48,white,9);
 }
 }
 pop();}
 }
 pop();}
void titleScene(double t){
 bands(t,tar,.077);
 for(int i=0;i<25;i++){
 double x=730+220*rnd(i),y=147+i*29;
 path({{x-200,y},{x,y},{x+85,y+85},{1348,y+85}},tar,1.5,.23);
 disc(x-200,y,4,tar,.5);double f=fract(t*.42+i*.217);
 disc(1350-f*(1350-x-85),y+85,4,coral);}
 chip(t);
 double e=ease(3.94,4.44,t);
 push(-900*e,0);
 tag("ANTHROPIC",98,226);text("开源研究预览",316,226,31,tar,han);
 double w=type("Rattle",fat,314).bounds.size.width;
 for(int i=6;i>=1;i--)outlineType("Rattle",94+10*i,490-12*i-13*i*(1-in(t)),314,coral,.17+.06*(6-i),2,fat,0);
 text("Rattle",94,490,314,tar,fat);double contact=in(t,1.54,.65);
 box(98,645,725*contact,9,coral);
 textIn("新编程语言",99,762,111,t-1.46,tar);
 if(t>3.45){double u=in(t,3.45,.38);push(153+w,522,-.16,1+.13*jump(t-3.62));disc(0,0,42*u,coral);spark(0,0,29*u,white,t);pop();blast(154+w,522,(t-3.55)/.73,266,coral);}
 pop();}
// The traces fan out through four layers, then converge under one inspection lens.
void checkScene(double t){
 double u=t-4.44,f=ease(5.94,6.55,t),p=ease(6.57,8.98,t),z=ease(9.93,10.48,t);
 if(u<2.13){
 push(960,516,-.088+.072*u,.82+.16*in(u)+.02*f);
 for(int i=-3;i<=3;i++){
 if(i)outlineType("VERIFICATION",0,i*252,275,coral,.55,2.5);
 }
 textIn("形式化",108,0,295,u+.2,tar,han,1);
 textIn("验证",151,0,295,u-.36,coral);
 line(-896,184,-890+1780*in(u,.36),184,tar,6);
 pop();}
 if(t<5.94)return;
 push();CGContextClipToRect(c,CGRectMake(0,0,1920*f,1080));box(0,0,1920,1080,paper);bands(t,tar,.063);
 push(1322,523,.06*sin(t*1.5)-.18*z,1+3*z);
 push(-1322,-523);
 for(int layer=0;layer<5;layer++){
 double s=layer*191+666;
 for(int j=-4;j<=4;j++){
 double y=520+j*(83-9*layer)+27*sin(t*1.8+layer+.43*j);
 double h=520+j*(74-9*layer)+27*sin(t*1.8+layer+1+.43*j);
 int id=(j+4+3*layer)%6;
 wire(s,y,s+191,h,tar,1.65,.53);wire(s,y,s+191,1040-h,tar,1.1,.26);
 double v=fract(.75*t+id*.14);disc(s+191*v,mix(y,h,ease(0,1,v)),3.6,coral);
 if(p*6>=layer){wire(s,y,s+191,h,coral,j==0?6:2,.9);disc(s,y,7,coral);}
 else disc(s,y,6,tar);}
 }
 // Scanning glass, edge graduation and aperture.
 double xx=mix(914,1467,p),yy=525+53*sin(p*tau);push(xx,yy,.23*t);
 disc(0,0,221,bone,.86);oval(0,0,224,224,tar,9);oval(0,0,246,246,tar,2);
 gaugeMarks(242,0,tau,120,tar,21);
 arc(0,0,259,-1,1,coral,11);dialText("PROOF  /  AnTT   +   PROOF  /  AnTT",279,0,23,tar,.082);
 for(int i=0;i<12;i++){push(0,0,i*tau/12);poly({{0,-216},{83,-199},{119,-107},{-20,-165},{0,-216}},i%3?tar:coral,1.8);pop();}
 pop();
 if(t<8.76){text("∀x",xx,yy-24,153,tar,"TimesNewRomanPS-BoldItalicMT",.5);text("SPEC",xx,yy+88,35,blood,tech,.5);}
 else{badge(xx,yy,2.65,true,in(t,8.76,.26),coral);blast(xx,yy,(t-8.87)/.85,563,orange);}
 pop();pop();
 box(0,174,600,656,paper,.98);tag("AnTT   /   01",94,270);
 textIn("数学证明",90,432,112,u-1.72,blood);
 textIn("逐步检查",91,586,111,u-3.77);
 if(t>8.4){line(95,693,552,693,tar,2);text("是否符合要求？",95,751,49,tar,han);}
 pop();}
void meter(double t){
 double u=t-10.48;double sprint=ease(.62,2.15,u);
 push(940,620,-.14+.14*sprint,1.35-.35*in(u)+.5*ease(2.33,2.7,u));
 for(int i=0;i<3;i++){
 double r=558+60*i;oval(0,0,r,r,white,2,.62);push(0,0,i+u*.3);gaugeMarks(r,0,tau,200,white,21,.8);pop();}
 for(int i=-1;i<=1;i+=2){cog(i*682,-176,135,u*i,18,bone,coral);cog(i*862,-254,69,-u*i*2,9,bone,coral);}
 disc(0,0,507,tar);oval(0,0,494,494,bone,4);
 gaugeMarks(473,-3.26,.12,120,bone,68);
 for(int i=0;i<=8;i++){double a=-M_PI+i*M_PI/8;text(to_string(10*i),372*cos(a),372*sin(a),46,bone,tech,.5);}
 double a=-3.03+2.71*sprint+.03*sin(21*u);
 arc(0,0,490,-3.16,a,coral,20);
 push(0,0,a);poly({{-80,-25},{431,0},{-80,25}},coral,0);line(0,0,380,0,white,3);pop();
 disc(0,0,65,coral);screw(0,0,28);
 text("解压有多快？",0,187,91,bone,han,.5);
 pop();}
void throughput(double t){
 double u=t-13.17;
 bands(t,tar,.06);
 textIn("整文件解压",94,193,89,u);text("相对吞吐量",595,197,36,tar,han);
 double s=in(u,.37,1),q=ease(.88,2.85,u);
 for(int i=0;i<2;i++){
 double y=415+i*242,len=743*(i?1.51*q:s),v=95+len;
 int color=i?coral:tar;
 text(i?"Rattle":"libdeflate",101,y-86,47,color,sans);
 for(int g=0;g<42;g++){
 double x=102+27*g;rect(x,y-23,19,89,tar,1,.2);
 }
 if(len>1){
 push();CGContextClipToRect(c,CGRectMake(89,y-68,len+8,179));
 for(int g=0;g<42;g++){
 double x=102+27*g,d=14+10*sin(2*u+g*.25);box(x,y-23,19,89,color);
 poly({{x,y-23},{x+d,y-40},{x+d+19,y-40},{x+19,y-23}},i?0xffac48:smoke,0);
 poly({{x+19,y-23},{x+19+d,y-40},{x+19+d,y+49},{x+19,y+66}},i?rust:0x48423c,0);
 }
 pop();
 line(v,y-41,v,y+78,color,3);flash({v,y-42},19,color);}
 if(!i)text("1.00×",884,y+21,57,tar,tech,0,s);
 }
 line(100,783,1813,783,tar,2);
 text("AMD EPYC 9R45    /    zlib    /    42 个文件    /    预热进程",99,843,35,tar,cnRegular);
 text("Anthropic 初测",1816,843,31,tar,han,1);
 if(u<2.48){push(1494,480,-.13+.11*u);for(int j=10;j>=0;j--){push(j*14,-j*11,-.018*j);
 box(-128,-127,248,328,j?bone:coral);rect(-128,-127,248,328,tar,2);
 if(!j){text("42",0,0,146,white,fat,.5);text("FILES",0,117,32,white,tech,.5);}pop();}pop();}
 else{double z=in(u,2.48,.45);push(1547,522,-.085*(1-z),.56+.44*z+.045*jump(u-3));
 for(int j=-2;j<=1;j++)if(j)outlineType("1.51×",0,j*127,162,coral,.36,2);
 box(-292,-107,585,215,paper);text("1.51×",0,0,201,coral,fat,.5);
 pop();blast(1520,509,(u-2.76)/.83,418,coral);}}


// Flying over a deforming wire surface, projected from a moving eye.
// The pulse changes lanes as the grid opens a shorter route.
void landscape(double t){
 double u=t-18.13,v=ease(1.58,3.07,u),cut=ease(4.37,5.49,u);
 push(960,498,.10*cos(u*1.25)-.16*cut,1+.023*kick(t));
 auto xyz=[&](double x,double z)->P{
 double track=z+u*(u<2?5.2:5.2+1.4*ease(2,4,u));
 double h=2.12*sin(x*.44+track*.32)+.93*sin(track*.9-x*.72)+1.29*sin(x*.22-track*.5);
 double X=x+3.1*sin(track*.42)*(1-cut);
 double Y=6+h*(1-.75*cut)+1.35*cos(u*.9);
 double f=934/(z+5.5);return {X*f,(Y*f-390)*(1.-v*.14)-30};};
 for(int j=66;j>=-3;j--){
 double z=j*.59-fract(u*8.7)*.59;
 vector<P> a;
 for(int i=-48;i<=48;i++)a.push_back(xyz(i*.5,z));
 path(a,white,j%5==0?2.5:1.35,.26+.52*ease(38,2,z));
 }
 for(int j=-34;j<=34;j++){
 vector<P> a;for(int i=88;i>=-4;i--)a.push_back(xyz(j*.62,i*.43));path(a,white,j%5==0?2.25:1.4,.5);}
 for(int i=0;i<167;i++){double r=fract(rnd(i)+.37*u),a=rnd(i*7)*tau;double d=230+r*r*1100;
 double l=75*r*r+4;line(cos(a)*d,sin(a)*d,cos(a)*(d+l),sin(a)*(d+l),white,1.5+r,.9*r);}
 auto road=[&](double x)->P{return {x,135+186*(1-cut)*sin(x*.0062+2*u)+.11*x};};
 vector<P> a;for(int i=-67;i<=67;i++)a.push_back(road(i*18));path(a,tar,14);path(a,white,4);
 double x=-1030+2060*fract((u+.33)*.347);
 string word= u<2.56?"S P E E D   /   ":"O P T I M I Z E   /   ";
 for(int j=0;j<58;j++){
    double xx=-1110+j*39+39*fract(u*1.4);P q=road(xx);
    double theta=atan(.11+1.15*(1-cut)*cos(xx*.0062+2*u));
    push(q.x,q.y,theta);text(word.substr((j+200*word.size()-int(u*1.4))%word.size(),1),0,-45,42,bone,tech,.5,.95);pop();
 }
 P h=road(x);for(int i=0;i<30;i++){
 P p=road(x-8*i);disc(p.x,p.y,19-i*.54,white,.98-i*.03);}
 flash(h,64,white);
 for(int i=0;i<17;i++){P p=road(145*i-1200-fract(u)*145);
 push(p.x,p.y,atan(.11+1.15*(1-cut)*cos(p.x*.0062+2*u)));text(">>",0,39,27,white,tech,.5);pop();}
 pop();
 double d=u<1.88?u:u<4.09?u-1.88:u-4.09;
 string q=u<1.88?"但问题来了":u<4.09?"AI 把程序改快了":"结果也改了？";
 push(950,316,.05*sin(u*1.4),.92+.08*in(d)+.16*exp(-7*d));
 auto w=type(q,han,176).bounds.size.width;
 for(int i=0;i<3;i++){push(-.5*w-53,(-139+i*9),-.013);box(0,-4,w+106,240,i==2?tar:i==0?white:blood);pop();}
 textIn(q,0,-13,176,d+.12,white,han,.5);pop();
 if(u>4.8){double v=ease(4.8,6.3,u);for(int j=0;j<7;j++){
 double s=fract(.29*u+j*.156);push(1930-2280*s,682+210*sin(j*13.47),.54-s, .5+.9*rnd(j));
 if(abs(s-.48)>.27){box(-83,-101,166,202,paper);text("?",0,0,151,tar,fat,.5);hatch(-83,78,166,22,orange);}pop();}}
}

// One orange signal, from a proof and a profiler to the stadium track.
void dual(double t){
 double u=t-3.45,d=in(u,0,.65);
 bands(t,tar,.06);
 poly({{1060+520*(1-d),70},{2000,70},{2000,1100},{807+520*(1-d),1100}},coral,0);
 for(int j:{0,1}){
 double x=j?1420:502,y=490;
 int k=j?white:tar;
 push(x,y,(j?1:-1)*.17*(1-d),.65+.35*d);
 for(int i=0;i<3;i++){push(0,0,(j?-1:1)*u*(.3+i*.16));double r=330+34*i;
 oval(0,0,r,r,k,1.5,.49);gaugeMarks(r,0,tau,120,k,20,.65);arc(0,0,r,-1,.14,k,6);pop();}
 if(!j){
 for(int i=-3;i<=3;i++){double h=sin(u*5+i*.92)*57;
 wire(-274,i*38,0,h,k,1.6,.55);wire(0,h,274,-i*38,k,1.6,.55);
 for(int a:{-1,1})disc(a*274,i*38,5,k);}
 badge(0,-30,2.24,true,in(u,.06,.57),coral);
 }else{
 gaugeMarks(245,-M_PI,0,80,k,37);arc(0,0,246,-M_PI,0,k,4);
 double a=-3.+2.68*in(u,.24,1.14);
 push(0,0,a);poly({{-36,17},{236,0},{-36,-17}},tar,0);pop();disc(0,0,32,tar);disc(0,0,9,white);}
 text(j?"02":"01",0,-282,38,k,tech,.5);
 textIn(j?"解压提速":"形式化验证",0,168,83,u-.18*j,k,han,.5);
 pop();}
}
void tunnel(double t){
 double u=t-22.15,p=ease(1.38,2.36,u);
 // A curving zlib stream. Each cross section has its own projected centre and radius.
 auto corner=[&](double a,double z)->P{
  double f=1220/(z+1.48),q=z+u*6;
  return {960+f*(cos(a)*2.12+.86*sin(q*.49)),504+f*(sin(a)*1.58+.48*cos(q*.64))};};
 for(int i=0;i<68;i++){
 vector<P> curve;for(int j=0;j<89;j++)curve.push_back(corner(i*tau/68.,j*.38));
 path(curve,white,i%4?1.2:3,i%4?.35:.75);}
 for(int j=41;j>=0;j--){
 double z=(j+1-fract(u*6/.85))*.85;
 vector<P> curve;for(int i=0;i<=68;i++)curve.push_back(corner(i*tau/68.,z));
 path(curve,j%4==0?tar:bone,j%4?1.4:4,.7);
 for(int i=0;i<10;i++){double a=(i+.27)*tau/10+.19*sin(z+6*u);
 P h=corner(a,z);push(h.x,h.y,a+M_PI_2,4/(z+1.48));
 box(-47,-22,94,44,i%3?paper:tar);
 static const string bytes[]={"78","01","7B","DA","B5","E0","D9","A6","9D","C4"};
 text(bytes[i],0,0,35,i%3?tar:paper,tech,.5);pop();}}
 double y=505-235*p;
 push(960,y,-.07+.035*u,1+.03*kick(t));
 if(u<1.8){double z=1+ease(1.38,1.8,u)*3;
 push(0,0,0,z);
 box(-411,-147,822,294,tar);hatch(-385,-122,770,20,paper,10,.68);
 text("解压弹幕",0,18,164,paper,han,.5);pop();}
 else {box(-371,-92,742,184,tar);textIn("目标   × 7",0,0,128,u-1.8,bone,han,.5);}
 pop();}
void ticket(double x,double y,double angle,double scale,int i,int fg=coral,double punch=0){
 if(scale<.005)return;
 push(x,y,angle,scale);
 auto shape=[&](int k){poly({{-80,-81},{-65,-96},{65,-96},{80,-81},{80,81},{65,96},{-65,96},{-80,81}},k,0);};
 push(6,10);shape(tar);pop();shape(tar);push(0,0,0,.97);shape(fg);pop();
 int f=fg==bone?tar:white;
 line(-63,-51,63,-51,f,2,.86);line(-63,44,63,44,f,2,.87);
 text("0"+to_string(i+1),-60,-71,25,f,tech);
 for(int j=0;j<4;j++)box(14+j*12,-80,7,16,f,j==i%4?1:.43);
 text("加油",0,-4,62,f,han,.5,1,123);
 for(int j=0;j<32;j++)box(-60+j*3.74,58,1.1+2.3*rnd(i*66+j),23,f);
 if(punch>0){disc(0,0,punch*55,tar);spark(0,0,punch*38,white);}
 pop();}
void shower(double t){
 for(int j=0;j<7;j++){
 double q=t-24.19-.13*j,b=in(q,-.2,.28),v=ease(25.52,25.8,t);
 if(q<-.2)continue;
 double x=(j-3)*244,y=555+15*cos(5*t+j);
 push(960,0);ticket(x*b,y-135*(1-b)+v*(j-3)*28,(1-b)*2.5+.075*sin(j+4*t)-v*.15,(.1+1.13*b)*(1+v*2),j,j%2?bone:tar);pop();
 blast(960+x,y,q/.55,235,white,22);}
}
void pennant(double x,double y,double r,double u,double s,int col){
 push(x,y,r,s);line(0,0,0,-127,tar,5);
 vector<P>a,b;for(int i=0;i<=19;i++){
 double h=sin(.42*i-u*5)*8*i/19.;
 a.push_back({i*5.,-126+h});b.push_back({i*5.,-65-i*.86+h});}
 for(auto it=b.rbegin();it!=b.rend();it++)a.push_back(*it);poly(a,col,0);pop();}
void arena(double t,double tilt){
 // tiered stadium seating, floodlights, curve of the track and moving near rail
 box(-500,-540,3000,1900,bone);
 for(int i=0;i<4;i++){
 double x=202+i*501,y=135+40*abs(i-1.5);
 push(x,y,(i-1.5)*.08);
 for(int j:{-1,1})line(j*13,25,j*19,187,tar,3);
 for(int j=0;j<4;j++){line(-14,28+31*j,14,59+31*j,tar,2);line(14,28+31*j,-14,59+31*j,tar,2);}
 box(-92,-40,184,80,tar);
 for(int b=0;b<3;b++)for(int a=0;a<8;a++)disc(-77+22*a,-23+b*23,8.3,((a+b+i)%6)?bone:coral);
 glow(0,0,185,0xffdd8d,.42+.3*kick(t));pop();}
 for(int i=0;i<28;i++){
 double x=-172+85*i;
 double y=304-113*pow((x-960)/1000,2);
 if(i%3==0)pennant(x,y,.17*sin(t*3+i),t+i,.67+.24*rnd(i),i%2?coral:tar);
 }
 for(int j=0;j<5;j++){
 double base=289+25*j;
 for(int i=-10;i<96;i++){
 double x=i*24.+11*(j%2),y=base-93*pow((x-960)/1000.,2);
 int col=rnd(j*197+i)>.59?coral:tar;
 double d=7.*sin(t*5.8+i*.32+j)*sin(t*2+j*.2);
 disc(x,y+d,8,col,.74);box(x-9,y+9+d,18,22-d,col,.79);
 if((i+j)%5==0)path({{x-14,y-12+d},{x,y+20},{x+14,y-12+d}},col,4);}}
 for(int j=0;j<2;j++){
 vector<P>top,bt;
 for(int i=-15;i<=87;i++){
 double x=i*27.,y=413-96*pow((x-960)/1000.,2)+j*434.;
 top.push_back({x,y});bt.push_back({x,y+49});}
 auto q=top;for(auto it=bt.rbegin();it!=bt.rend();++it)q.push_back(*it);
 poly(q,tar,0);path(top,coral,6);path(bt,coral,5);
 for(int i=-2;i<14;i++){double x=185*i-fract(t*(j?.83:.43))*185,y=438-96*pow((x-960)/1000.,2)+j*434.;
 push(x,y,-.000192*(x-960));text(j?"RATTLE  ///":" >>  COPY",0,0,24,bone,tech,.5);pop();}}
 for(int j=0;j<=6;j++){
 double y=455+63*j;
 line(-300,y,2230,y,coral,2,.65);}
 for(int i=-36;i<37;i++){double x=i*39+960;
 line(x,452,x+(x-960)*.26,829,coral,i%5==0?2:1.2,.27);}
 for(int i=-2;i<21;i++){
 double x=i*120-120*fract(t*.73);path({{x,772},{x+24,791},{x,810}},coral,6,.65);}
}
void arcCopy(double from,double to,double y,double progress,double height,int col){
 vector<P> curve;
 for(int k=0;k<=36;k++){double f=progress*k/36;curve.push_back({mix(from,to,f),y-sin(f*M_PI)*height});}
 path(curve,bone,10);path(curve,col,5);
 P a=curve.back();disc(a.x,a.y,9,col);
}
void headline(string l,string n,double u,int bg=tar,int fg=white){
 double w=type(l,han,78).bounds.size.width+type(n,tech,89).bounds.size.width+139;
 push(960,246+18*(1-in(u)),.018*sin(u*3),.88+.12*in(u,0,.35)+.05*jump(u));
 box(-w/2+9,-68,w,160,coral);box(-w/2,-78,w,160,bg);
 text(l,-w/2+44,0,78,fg,han);
 text(n,w/2-44,0,89,bg==tar?coral:tar,tech,1);pop();}
void lanes(double t){
 bool slow=t<29.22,back=t>=41.46,finish=t>=47.4;
 
 double shake=t<38.57?0:exp(-7*(t-38.57))*sin(63*t);
 double zoom=ease(39.35,40.44,t)*(1-ease(41.39,42.09,t));
 double pivot=ease(33.98,34.65,t)*(1-ease(35.6,36.06,t));
 double cam=1+.51*zoom+.08*pivot+.33*(1-in(t,slow?25.66:33.94,.55));
 push(960-810*zoom+50*shake+70*pivot,530+16*shake-91*zoom,.032*sin(2*t)+.046*shake+.06*zoom,cam);
 push(-960,-530);arena(t,0);
 double step=200,origin=226,yy=629;
 auto at=[&](int i){return origin+step*i;};
 double xend=at(6)+107;
 for(int i=0;i<7;i++){
 double x=at(i);
 rect(x-87,yy-104,174,208,tar,3,.39);
 text("0"+to_string(i+1),x,yy,45,tar,tech,.5,.26);
 for(int d:{-1,1})for(int b:{-1,1})reg(x+87*d,yy+104*b,tar,7);}
 // checkerboard boundary
 for(int a=0;a<2;a++)for(int b=0;b<26;b++)box(xend-10+14*a,450+b*15,14,15,(a+b)%2?paper:tar);
 line(xend-11,443,xend-11,849,tar,3);line(xend+18,443,xend+18,849,tar,3);
 box(xend-74,385,149,61,tar);text("终点 7",xend,416,34,bone,han,.5);
 double over=ease(38.48,38.63,t)*(1-ease(41.49,42.3,t));
 if(!slow && t>37.7 && t<42.36){glow(at(7),yy,252,orange,over);
 for(int j=0;j<46;j++){double a=tau*rnd(491+j),p=(t-38.55)/(1.1+rnd(j)*.64),r=533*arrive(p)*rnd(j*9);
 if(p>0&&p<1){push(xend+cos(a)*r,yy+sin(a)*r+360*p*p,p*j);box(-7,-15,14,30,j%3?coral:tar,1-p);pop();}}
 blast(xend,yy,(t-38.56)/.79,526,coral);}
 if(slow){
 for(int i=0;i<7;i++){
 double hit=i?28.07+(i-1)*.19:27.55;
 double move=in(t,hit-.24,.26);
 if(move<.01)continue;
 if(i&&move<1)arcCopy(at(i-1),at(i),yy,move,162,coral);
 ticket(at(i)-step*(1-move),yy-150*sin(move*M_PI),-.28*(1-move),(.55+.45*move)+.16*jump(t-hit),i,i?coral:tar);}
 }else{
 double undo=ease(41.44,42.28,t);
 for(int i=0;i<8;i++){
 int source=i==0?0:i<2?1:i<4?2:4;
 double hit=i==0?34.1:i==1?34.66:i<4?36.04:38.60;
 if(i>=4&&t>=42.3)hit=47.91+.15*(i-4);
 if(i==7&&t>=42.3)continue;
 double travel=i>=4&&t<41.5?.59:.49;
 double f=ease(hit-travel,hit,t);if(i==7&&t>=38.01&&t<38.6)f=ease(38.01,38.6,t);
 if(i>=4&&t<42.3)f*=1-undo;
 if(f<=.0001)continue;
 double x=at(i-source)+source*step*f, h=sin(f*M_PI)*(110+source*22),ang=-.15*sin(f*M_PI);
 if(i>=4&&t<41.41&&i==7){ang+=over*.24;x+=over*71;h+=over*43;}
 if(source&&f<.994)arcCopy(at(i-source),at(i),yy,f,110+source*22,tar);
 ticket(x,yy-h,ang,(i?1:f)*(1+.12*jump(t-hit)),i,i==7?tar:i<4?coral:bone);}
 if(back&&t>42.55&&t<47.73){
 double left=at(4)-91,right=xend-21,top=507;
 hatch(left,top,right-left,235,coral,16,.38);
 rect(left,top,right-left,235,coral,5);
 for(int i=4;i<7;i++){disc(at(i),yy,43,paper);text("+",at(i),yy,77,coral,tech,.5);}
 double ry=493;line(left,ry,right,ry,tar,4);for(double a:{left,right})line(a,ry-16,a,ry+16,tar,5);}
 }
 pop();pop();
 if(slow){
 if(t<27.9)headline("逐个复制"," +1",t-25.71);
 else headline("复制次数",to_string(clamp(1+int(floor((t-28.07)/.19)),0,6))+" / 6",t-27.9);
 }else if(t<38.52){
 if(t<35.45)headline("整段复制","1 → 2",t-33.97);
 else if(t<37.08)headline("整段复制","2 → 4",t-35.42);
 else headline("整段复制","4 → ?",t-37.07);
 }else if(!back){
 headline(t<39.55?"越过终点":"多了一个！","8 > 7",t-38.5);
 if(t>39.52){push(1424,445,.12,1+.12*jump(t-39.59));badge(0,0,1.24,false,in(t,39.52,.28),blood);pop();}
 }else if(t<42.81)headline("倒回上一步","8 → 4",t-41.46);
 else if(t<45.22)headline("最多补齐缺口","7 − 4 = 3",t-42.81);
 else if(t<46.3)headline("已经写好","4",t-45.21);
 else if(t<47.5)headline("还差三个","7 − 4",t-46.3);
 else{headline("刚好七个","4 + 3 = 7",t-47.5);blast(960,542,(t-48.21)/.74,863,coral,104);badge(1513,470,1.25,true,in(t,48.17,.22));}
}

void copier(double t){
 double u=t-29.2,open=ease(1.83,2.79,u);
 push(960,506,-.17+.075*u,1.25-.25*in(u,0,.69)+.21*ease(4.31,4.8,u));
 for(int m=0;m<4;m++){
 push(0,0,(m%2?1:-1)*u*(.35+m*.07));double r=341+84*m;
 oval(0,0,r,r,bone,2,.72);gaugeMarks(r,0,tau,108+12*m,white,26,.64);
 for(int j=0;j<4;j++)arc(0,0,r,j*M_PI_2,.52+j*M_PI_2,white,7);
 if(m==1)dialText("COPY ENTIRE BLOCK   /   RATTLE   /   COPY ENTIRE BLOCK   /   RATTLE   /   ",457,0,36,white,.081);
 pop();}
 for(int i=0;i<205;i++){
 double a=i*2.41+u*.27,r=340+fract(rnd(i)+u*.27)*900;
 line(r*cos(a),r*sin(a),(r+55)*cos(a),(r+55)*sin(a),bone,2,.58);}
 if(open<1){
 double d=1-open;push(0,0,-.22*sin(u*2),d);
 cog(0,0,331,u*.55,32,tar,white);disc(0,0,255,tar);
 text("×2",0,-46,251,white,fat,.5);text("整段复制",0,116,58,bone,han,.5);pop();}
 if(open>.01){
 push(0,0,0,open);box(-613,-310,1226,620,tar);
 hatch(-605,-300,1210,37,bone,16,.53);hatch(-605,263,1210,37,bone,16,.53);
 double f=ease(2.7,3.83,u);
 text("原稿", -542,-120,47,white,han);text("副本",-542,116,47,bone,han);
 for(int j=0;j<2;j++){
 double x=-35+j*221;
 ticket(x,-117,0,1.1,j,bone);ticket(x,-117+232*f,0,1.1*f,j+2,coral);}
 double scan=-475+1040*ease(2.49,4.53,u);
 line(scan,-248,scan,245,white,5);flash({scan,0},53);
 pop();}pop();}
void stairs(double t){
 double u=t-48.69,focus=ease(2.8,4.22,u);
 bands(t,tar,.052);
 push(965,524,-.042+.058*sin(t*.89),.96+.09*focus);
 for(int i=0;i<14;i++){
 double x=-860+126*i;path({{x,330},{x+182,182},{x+182,-366}},tar,1.4,.26);
 reg(x,362,tar,6);}
 double limit=ease(.91,1.77,u);
 for(int i=0;i<7;i++){
 double y=311-84*(i+1);
 line(-849,y,850,y,tar,1.5,.25);}
 line(-840,-277,-840+1702*limit,-277,coral,7);
 double x=-798;
 for(int j=0;j<4;j++){
 double f=in(u,.12+j*.42,.62);
 if(f<.02)continue;
 int n=1<<j;if(j==3)n=7;
 int col=j==3?coral:tar;
 double y=311-84*n*f;
 for(int g=0;g<n;g++){
 double a=311-(g+1)*84*f,z=84*f;
 poly({{x+280,a},{x+332,a-41},{x+332,a-41+z},{x+280,a+z}},col==tar?smoke:rust,0);
 box(x,a,280,z-1,col,.96);
 if(z>46)text("加油",x+141,a+40,40,white,han,.5);}
 poly({{x,y},{x+52,y-41},{x+332,y-41},{x+280,y}},j==3?hot:steel,0);
 if(j<3)text(to_string(n),x+138,y-115,110,tar,fat,.5);
 else{badge(x+303,y+11,1.02,true,in(u,2.15,.37),tar);text("7",x+142,y-93,105,coral,fat,.5);}
 x+=423;}
 pop();
 if(t<50.44)textIn("每轮都增加",98,230,99,u,tar);
 else{box(80,130,807,214,paper,.96);textIn("不超过目标",95,220,105,u-1.73,coral);}
}
void many(double t){
 double u=t-52.86,f=ease(.02,1.34,u),fold=ease(1.61,2.4,u);
 push(960,508,-.29+.34*f+.15*fold,(1+10*pow(1-f,3))*(1+1.8*fold));
 // 23 by 30 + 11. Every cell carries one repeat.
 for(int i=0;i<701;i++){
 int row=i/30,col=i%30;
 double y=(row-11.5)*34,x=(col-14.5)*61+(row==23?580:0);
 if((abs(x)>1200||abs(y)>710)&&f<.3)continue;
 double phase=sin(i*.124+t*6);y+=phase*14*(1-f);
 double a=i*tau/701+t;
 x=mix(x,368*cos(a),fold);y=mix(y,266*sin(a),fold);
 int k=(col+row)%6==0?tar:coral;
 push(x,y,.07*phase*(1-f)+fold*a,.94+.06*phase);
 box(-30,-16,60,32,k,.72+.2*sin(i*.3+3*u));
 text("加油",0,0,23,white,han,.5);pop();}
 pop();
 
 push(960,503,-.053,1+.1*jump(u+.01));
 box(-399,-201,796,403,tar);rect(-382,-183,761,368,white,2);
 text("701",0,-31,302,bone,fat,.5);text("同一条规则",0,135,53,white,han,.5);
 for(int i:{-1,1})spark(321*i,-24,37+10*kick(t),coral,t);
 pop();}
void proof(double t){
 double u=t-56.96,done=ease(1.62,3.34,u),turn=ease(3.51,4.04,u);
 bands(t,tar,.056);
 push(960,571,-.08+.075*sin(1.48*u),1+.018*kick(t)+turn*1.6);
 auto curve=[&](double x,int sign,double lane)->P{
 double a=(x+500)/131-3.1*u;
 double merge=1-ease(-525.,414.,x);
 double y=(sign*(195+sin(a)*85)+lane*(10+4*cos(a)))*merge;
 return {x,y+36*sin(x/190+u*3)};};
 for(int d:{-1,1}){
 int k=d>0?coral:tar;
 for(int j=-9;j<=9;j++){
 vector<P> v;
 for(int i=-67;i<=45;i++)v.push_back(curve(17*i,d,j));
 path(v,k,j==0?7:1.6,j==0?1:.44);
 double b=-1110+1700*fract(u*.69+rnd(j+100));
 P q=curve(b,d,j);disc(q.x,q.y,4.9,k);
 }
 for(int i=0;i<13;i++){
 double x=-1130+1490*fract(u*.38+double(i)/13);
 P q=curve(x,d,0);P s=curve(x+1,d,0);
 push(q.x,q.y,atan(s.y-q.y),.97-.51*ease(-173,446,x));
 box(-40,-29,80,58,k);text(i%2?"9D":"E0",0,0,34,white,tech,.5);pop();}
 }
 for(int i=0;i<3;i++){
 push(530,0,u*(i%2?-.54:.32));
 int r=215+36*i;oval(0,0,r,r,tar,2);gaugeMarks(r,0,tau,120,tar,24,.66);
 arc(0,0,r,-1.2,1.4,coral,10);pop();}
 disc(530,0,207,tar);text("=",530,-7,281,white,tech,.5);
 if(done>.01){disc(530,0,203*done,coral);badge(530,0,3.16,true,done,coral);blast(530,0,(u-3.27)/.65,525,coral);}
 pop();
 for(int i=0;i<2;i++){
 int k=i?coral:tar;double y=i?823:278;
 box(86,y-54,260,106,k);text(i?"优化版":"参考解法",216,y,47,white,han,.5);}
 box(450,104,1020,122,paper,.97);
 textIn(u<2.48?"同样的输入，结果相同吗？":"逐步检查证明",960,161,75,u<2.48?u:u-2.48,tar,han,.5);
 box(427,839,1066,82,paper,.98);text("对所有有效输入，输出空间充足时逐字节相同",960,878,42,tar,han,.5);
}
void finalSpin(double t){
 double u=t-60.95;
 int k=t<65.94?tar:white;
 push(960,515,.08*sin(u*2),1+.07*kick(t));
 for(int m=0;m<54;m++){
 double a=(m+1.)/54,r=214+a*1110;
 vector<P>v;
 for(int j=0;j<=90;j++){
 double q=tau*j/90;
 double p=r+sin(q*6-u*4+a*11)*48+sin(q*2+3*a-u*1.6)*73;
 v.push_back({cos(q)*p,sin(q)*p*.78});}
 path(v,k,m%4==0?2:1.4,.37);}
 for(int i=0;i<126;i++){
 double a=i*2.4+u*.53,d=315+840*fract(rnd(i)+.16*u);
 push(cos(a)*d,sin(a)*d*.78,a,.48+rnd(i));box(0,0,35,7,k,.73);pop();}
 for(int i:{-1,1}){
 double a=u*2.99+i*M_PI_2;
 for(int j=0;j<60;j++){double q=a-.012*j;disc(655*cos(q),387*sin(q),14-.21*j,t<65.94?coral:tar,1-.016*j);}
 flash({655*cos(a),387*sin(a)},51,t<65.94?coral:white);}
 pop();
 if(u<3.02){
 push(0,0,0,1);chip(.7+u*.9);pop();
 box(49,243,816,536,paper,.984);tag("RATTLE   /   RESEARCH PREVIEW",98,306);
 textIn("未来",84,469,222,u,tar);
 textIn("AI 说，优化好了",95,691,91,u-1.49,coral,han);
 }else{
 bool last=t>=66.97;double p=t-(last?66.97:t>=65.94?65.94:63.97);
 string s=last?"证明呢？":t>=65.94?"快了多少？":"再问一句";
 push(960,502,-.06+.024*sin(u*3),.87+.13*in(p,0,.22)+.15*jump(p));
 double w=type(s,han,232).bounds.size.width;
 box(-w/2-79,-175,w+158,376,t>=65.94?tar:coral);
 box(-w/2-91,-187,w+158,376,t>=65.94?bone:tar);
 text(s,0,0,232,t>=65.94?tar:bone,han,.5);
 if(last){box(-w/2,138,w*in(p,.07,.47),14,coral);spark(w/2+26,-179,83,coral,t*1.7);}
 pop();
 if(last){blast(960,510,p/.82,1069,white,90);
 box(450,793,1020,94,tar);text("Rattle    /    Anthropic 开源研究预览",960,840,44,bone,han,.5);}}
}
void plate(double t){
 bool alt=(t>=9.47&&t<11.85)||(t>=15.7&&t<25.71)||(t>=29.22&&t<33.97)||t>=65.94;
 box(0,0,W,H,alt?coral:paper);
 if(alt)glow(1590,336,976,0xffbe56,.56);else glow(1480,600,1040,0xffd6a7,.28);
 push();CGContextClipToRect(c,CGRectMake(0,72,W,1008));
 if(t<3.45)titleScene(t*1.286);
 else if(t<5.21)dual(t);
 else if(t<9.47)checkScene(4.44+(t-5.21)*1.418);
 else if(t<11.85)meter(10.48+(t-9.47)*1.13);
 else if(t<15.7)throughput(13.17+(t-11.85)*1.28);
 else if(t<22.15)landscape(18.13+(t-15.7)*1.09);
 else if(t<25.71){tunnel(t);if(t>=24)shower(t);}
 else if(t<29.22)lanes(t);
 else if(t<33.97)copier(t);
 else if(t<48.69)lanes(t);
 else if(t<52.86)stairs(t);
 else if(t<55.21)many(t);
 else if(t<56.96)checkScene(4.44+(t-55.21)*.84);
 else if(t<60.95)proof(t);
 else finalSpin(t);
 pop();chapter(t,alt);voice(t);
 for(double q:{3.45,11.85,22.15,25.71,29.22,33.97,48.69,55.21,60.95})if(abs(t-q)<.15){
 double a=ease(q-.15,q+.15,t);
 for(int i=0;i<8;i++){double x=-2810+a*5040+(i%2?106:-106);
 box(x,135*i,2490,136,i%2?coral:tar);hatch(x+2247,i*135,221,134,bone,17,.8);}}
}

using Pixels=vector<unsigned char>;
struct Exposure{
 Pixels data=Pixels(N*4); CGContextRef ctx;
 Exposure(){ctx=CGBitmapContextCreate(data.data(),PW,PH,8,PW*4,cs,CGBitmapInfo(kCGImageAlphaPremultipliedLast)|kCGBitmapByteOrder32Big);
 if(!ctx)abort();CGContextTranslateCTM(ctx,0,PH);CGContextScaleCTM(ctx,PX,-PX);CGContextSetLineJoin(ctx,kCGLineJoinRound);}
 ~Exposure(){CGContextRelease(ctx);}
};
struct Studio{
 Exposure layers[4];
 vector<unsigned char> grain=vector<unsigned char>(65536);
 Studio(){for(int i=0;i<65536;i++)grain[i]=int(rnd(i*37)*5);}
 void frame(int f,Pixels &out){
 for(int i=0;i<4;i++){c=layers[i].ctx;plate(max(0.,(f+(i-1.5)*.05)/30.));CGContextFlush(c);}
 for(int i=0;i<N;i++){
 int g=grain[(i*31+f*277+77*(i/PW))&65535]-2;
 for(int k=0;k<3;k++){
 int j=i*4+k;out[j]=clamp(((layers[0].data[j]+layers[1].data[j]+layers[2].data[j]+layers[3].data[j]+2)>>2)+g,0,255);}
 out[i*4+3]=255;}}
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
