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
constexpr int totalFrames=2730;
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
 int ch=t<8.46?0:t<16.2?1:t<23.71?2:t<32.72?3:t<43.22?4:t<53.97?5:t<66.21?6:t<77.96?7:t<83.21?8:9;
 string labels[]={"RATTLE","TESTS","DECOMPRESS","SAMPLES","COUNTEREXAMPLE","BOUNDARY","PROOF","VERIFICATION","THROUGHPUT","RATTLE"};
 box(0,0,1920,73,alt?coral:paper,.97);
 if(t>=16.2&&t<64.46)text("原理演示",824,34,30,k,han,.5);
 for(int i=0;i<4;i++)poly({{62.+12*i,49},{72.+12*i,23},{80.+12*i,23},{70.+12*i,49}},alt?white:coral,0);
 text(string("RATTLE    /    FIG. ")+(ch<9?"0":"")+to_string(ch+1)+"   "+labels[ch],138,35,23,k,tech);
 for(int j=0;j<110;j++){
 double x=1012+j*6.1;box(x,30-(j%8==0?7:0),2,j%8==0?24:13,k,.28);}
 box(1012,26,665*t/91.,15,alt?white:coral);
 char tc[32];snprintf(tc,32,"%02d:%02d / 01:31",int(t)/60,int(t)%60);text(tc,1856,35,23,k,tech,1);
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
 if(u<1.8){double z=1-.33*ease(.88,1.5,u);
 push(0,0,0,z);
 box(-411,-147,822,294,tar);hatch(-385,-122,770,20,paper,10,.68);
 text("一条弹幕",0,18,164,paper,han,.5);pop();}
 else {box(-371,-92,742,184,tar);textIn("弹幕",0,0,128,u-1.8,bone,han,.5);}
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
 textIn(u<1.8?"写清要求":u<2.74?"AI 补上证明":"机器逐步检查",960,161,75,u<1.8?u:u<2.74?u-1.8:u-2.74,tar,han,.5);
 box(427,839,1066,82,paper,.98);text("输入有效、空间充足时，输出逐字节一致",960,878,43,tar,han,.5);
}

// A travelling perforated paper carries the source on one side and the proof on the other.
void page(double x,double y,double a,double sc,int mode,double u,bool showTitle=true){
 if(sc<.005)return;
 push(x,y,a,sc);
 int b=mode==1?coral:paper,fg=mode==1?white:tar;
 box(-298,-321,633,694,tar,.16);box(-316,-343,632,686,b);
 rect(-316,-343,632,686,tar,3);rect(-281,-307,562,611,fg,2);
 for(int j=0;j<15;j++)for(int d:{-1,1})disc(d*298,-306+j*43,7,tar,.82);
 if(showTitle){
 text(mode==1?"数学证明":mode==2?"要求":"程序代码",-242,-208,87,fg,han);
 text(mode==1?"02   /   PROOF":mode==2?"00   /   SPEC":"01   /   CODE",-240,-274,20,fg,tech);}
 line(-248,-138,248,-138,fg,3);
 for(int j=0;j<12;j++){
 double v=in(u,j*.054,.31);double x=-187+(j%4)*20;
 double y=-103+j*32;
 text(to_string(j+1),-239,y,16,fg,tech);
 for(int i=0;i<4;i++){
 double w=21+rnd(i*512+j+mode)*70;
 box(x,y-5,w*v,11,(i+j)%4?fg:mode==1?tar:coral,.83);x+=w+9;}}
 pop();}
void dossier(double t){
 double u=t-3.46,q=ease(1.05,1.99,u),r=ease(2.49,3.56,u),e=ease(3.38,4.3,u);
 bands(t,tar,.074);
 for(int j=0;j<31;j++){
 double x=960+37*cos(t+j),y=j*34+42;
 wire(-60,y,x,y+261*sin(.21*j+u),tar,1.2,.26);wire(x,y+261*sin(.21*j+u),1980,1080-y,coral,1.3,.39);}
 for(int i=0;i<3;i++){
 push(960,513,u*(i==0?.16:-.26));oval(0,0,414+82*i,414+82*i,tar,2,.25);
 gaugeMarks(414+82*i,0,tau,132,tar,20,.53);pop();}
 double x0=960-387*q;
 for(int i=4;i>0;i--) {push(x0-8*i,521+6*i,-.069-.014*i,.96);
 box(-316,-343,632,686,pale);rect(-316,-343,632,686,tar,2);pop();}
 page(x0,506,-.088+.03*sin(u*2),.98,0,u);
 page(955+406*q,504-260*(1-q),.105+.41*(1-q)-.07*r,q,1,u-1.24);
 if(q>.11){push(960,512,u*.15,q);
 disc(0,0,74,tar);text("+",0,-5,116,paper,tech,.5);pop();}
 if(u>2.52){
 push(960,551,-.085,(.62+.38*in(u,2.52,.25))*(1+.08*jump(u-2.7)));
 auto word=u<3.49?"证明什么？":"程序符合要求";
 double w=type(word,han,122).bounds.size.width;
 box(-w*.5-65,-104,w+130,208,tar);text(word,0,0,122,white,han,.5);
 if(e>.35)badge(w/2+62,-98,1.55,true,e,orange);pop();}
 blast(1310,413,(u-4.29)/.62,487,coral);}
void odometer(double t){
 double u=t-8.46,focus=ease(1.84,2.67,u),done=ease(2.74,4.5,u),next=ease(5.47,6.32,u);
 // Rings of previously tested inputs seen through a tilted test fixture.
 push(960,523,-.19+.19*focus,1.01+.09*(1-focus));
 for(int i=0;i<16;i++){
 double r=224+i*62;push(0,0,(i%2?1:-1)*u*.049);
 oval(0,0,r,r,white,2,.59);
 for(int j=0;j<20;j++){double a=(j+rnd(i))*tau/20;
 push(cos(a)*r,sin(a)*r,a+M_PI_2);
 if((i+j)%3==0){box(-32,-13,64,26,paper,.86);text("OK",0,0,18,tar,tech,.5);}
 else {line(-33,0,26,0,white,2,.8);disc(27,0,6,paper);}
 pop();}pop();}
 if(u<2.77){
 push(0,0,.052,1+1.35*focus);disc(0,0,389,paper);gaugeMarks(363,0,tau,126,tar,29);
 for(int j=0;j<4;j++){push(0,0,.6*u+M_PI_2*j);arc(0,0,387,0,.75,tar,8);pop();}
 text("写对了吗",0,-58,137,tar,han,.5);text("?",0,130,218,coral,fat,.5);pop();}
 if(focus>.04){
 push(0,0,.026*sin(t),focus);
 box(-837,-183,1674,390,tar);rect(-821,-167,1642,356,bone,2);
 for(int i=0;i<9;i++){
 double x=(i-4)*168+(i/3-1)*42;
 int fg=i==8&&next>.05?coral:paper;
 box(x-74,-124,148,248,fg);
 push(x,0);
 CGContextClipToRect(c,CGRectMake(-75,-123,150,246));
 double seq=done*100000000;
 double v=seq/pow(10,8-i);
 double digit=fmod(floor(v),10.)+ease(.86,1.,fract(v));
 if(i==8)digit+=next;
 if(done<1&&i==0)digit=ease(.975,1,done);
 for(int d=floor(digit)-1;d<=ceil(digit)+1;d++)text(to_string((d+10)%10),0,(d-digit)*241,221,tar,fat,.5);
 pop();
 line(x-74,0,x+74,0,tar,3,.49);
 if(i==2||i==5)text(",",x+104,90,104,paper,fat,.5);}
 for(int d:{-1,1})for(int b:{-1,1})screw(d*795,b*138,9,white);
 pop();}
 pop();
 if(u>2.44){
 string s=u<5.48?"跑测试":"下一次呢？";
 push(960,201,0,in(u,2.44,.33));box(-354,-84,708,168,paper);text(s,0,0,115,tar,han,.5);pop();
 if(u>4.71){
 push(960,822,-.041,in(u,4.71,.33));
 box(-305,-71,610,142,tar);text(u<5.55?"全部通过":"能保证吗？",0,0,79,paper,han,.5);
 if(u<5.55)badge(299,-67,1.1,true);pop();}}
}
void repeatFeed(double t){
 double u=t-16.2;
 if(u<2.27){
 tunnel(22.15+u*.703);
 if(u>1.1)for(int j=0;j<13;j++){
 double a=fract(.38*u+j*.077);
 double x=2210-2520*a;
 ticket(x,775+45*sin(x/272+u*.84),.21*cos(x/272+u*.84),.76*in(u,1.11,.36),j%8,j%3?bone:tar);}
 }else if(t<21.21){
 double z=ease(2.51,3.92,u);
 for(int i=0;i<14;i++){
 push(960,505,i*.07+t*.13);
 double r=273+62*i;oval(0,0,r,r,white,2,.56);gaugeMarks(r,0,tau,88,white,21,.68);
 pop();}
 for(int i=0;i<8;i++){double a=i*M_PI_4+.44*u;
 cog(960+634*cos(a),506+634*sin(a),107,u*1.4+i,19,bone,coral);}
 ticket(960,591,-.04+.45*(1-z),2.68+.11*jump(u-4),0,tar);
 push(942,202,-.03,1);box(-350,-68,700,136,white);
 text(t<20.25?"解压程序":"先写一个",0,0,84,tar,han,.5);pop();
 }else{
 copier(29.2+1.89+(t-21.21)*1.07);
 if(t>22.49){push(960,830,-.035,in(t,22.49,.3));box(-483,-59,966,118,paper);
 text("达到或超过目标，就停",0,0,62,tar,han,.5);pop();}}
}
void wall(double t){
 // Perspective fan-out of five deliberately biased sample cases.
 double u=t-23.71,m=ease(5.52,6.35,u),out=ease(8.48,9.01,u);
 string vals[]={"2","4","8","1,024","1,048,576"};
 double born[]={.06,1.63,2.29,3.51,5.74},pass[]={.92,2.1,2.89,5.12,8.05};
 int idx=0;while(idx<4&&u>=born[idx+1])idx++;
 bands(t,tar,.075);
 for(int j=0;j<2;j++)for(int i=0;i<15;i++){
 double y=163+i*49;double l=530+62*sin(i*.46+u*1.2);
 wire(l,y,1770,530+354*sin(u+i*.36),j?coral:tar,1.6,j?.21:.18,j?160:-91);}
 push(392-1330*out,503,-.026);
 box(-321,-364,651,748,tar);box(-331,-378,651,748,paper);rect(-331,-378,651,748,tar,4);
 for(int i=0;i<24;i++){disc(-308,-355+i*30,6,tar,.6);disc(301,-355+i*30,6,tar,.6);}
 text("测试记录", -252,-289,65,tar,han);
 text("01 – 05",244,-290,31,coral,tech,1);
 line(-260,-229,255,-229,tar,4);
 for(int j=0;j<5;j++){
 double y=-161+j*105;
 text("0"+to_string(j+1),-248,y,25,smoke,tech);line(-255,y+52,252,y+52,tar,1.6,.5);
 if(u>=born[j]){text(vals[j],-157,y,50,j==idx?coral:tar,tech);
 badge(209,y,.69,true,in(u,pass[j],.18),coral);}
 else text("···",-157,y,39,smoke,tech);}
 pop();
 push(1312-352*out,507,.06*cos(.96*u),1+.024*kick(t)+out*1.7);
 for(int i=0;i<4;i++){double r=370+i*39;push(0,0,(i%2?-1:1)*t*.4);
 oval(0,0,r,r,tar,1.53,.59);gaugeMarks(r,0,tau,140,tar,19,.7);arc(0,0,r,.54,1.9,coral,7);pop();}
 disc(0,0,350,paper);
 if(idx<3){
 double f=in(u,born[idx],.26);
 for(int i=0;i<(2<<idx);i++){
 double a=(i+.5)*tau/(2<<idx)+.14*u;
 ticket(cos(a)*274,sin(a)*274,.1*cos(a),.86*f,i,idx==0?tar:coral);}
 }else{
 push();CGContextClipToRect(c,CGRectMake(-329,-325,658,650));
 int n=idx==3?32:42;double gap=650./n;
 for(int j=0;j<n;j++)for(int i=0;i<n;i++){
 double x=(i-n*.5)*gap,y=(j-n*.5)*gap;
 double l=.5+.42*sin(5*u+j*.21+i*.3);
 box(x,y,gap-2,gap-2,(i+j)%4?coral:tar,l);}
 pop();}
 double appear=in(u,born[idx],.22);
 double w=idx==4?1030:idx==3?681:313;
 push(0,0,-.072,.84+.16*appear+.047*jump(u-born[idx]));
 box(-w/2+11,-129,w,277,coral);box(-w/2,-141,w,277,tar);
 text(vals[idx],0,-4,idx<3?209:idx==3?185:171,bone,fat,.5);
 badge(w/2-24,-114,1.22,true,in(u,pass[idx],.23),coral);
 pop();
 blast(0,0,(u-pass[idx])/.56,602,coral);
 pop();
}
void seven(double t){
 double u=t-32.72;
 for(int i=0;i<24;i++){
 push(960,507,.017*i-.12*u);
 double s=1+.26*i-.84*u;
 if(s>.05){rect(-184*s,-241*s,368*s,482*s,white,2,.65);}
 pop();}
 push(960,520,-.073+.03*u,.89+.11*in(u)+.08*jump(u-1.13));
 box(-347,-356,694,706,tar);text("7",0,-69,597,white,fat,.5);
 text("只要七个",0,248,74,coral,han,.5);pop();
 blast(960,532,(u-1.08)/.65,1072,bone);
}
void skip(double t){
 double u=t-43.22,z=ease(2.66,3.44,u),f=ease(3.57,4.41,u);
 bands(t,tar,.079);
 // Switch explicitly from successive doublings to equally spaced integers.
 if(z<1){
 push(960,504+922*z,.027*sin(u*2),1+.1*z);
 for(int i=0;i<6;i++){
 double x=-767+306*i,level=115-42*i,p=in(u,i*.38,.48);
 if(i)arcCopy(x-302,x,level+14,p,146,coral);
 push(x,level,0,.76+.24*p);
 disc(0,0,125,tar);disc(0,0,114,i&&p>.9?coral:paper);
 gaugeMarks(111,0,tau,48,tar,9);
 text(to_string(1<<i),0,0,111,i&&p>.9?paper:tar,fat,.5);pop();
 if(i)text("×2",x-153,level-147,34,tar,tech,.5, p);}
 text("从 1 开始，每次翻倍",0,-327,82,tar,han,.5);
 text("…    1,024    …    1,048,576    …",0,312,55,tar,tech,.5);pop();}
 if(z>.001){
 push(960,595-859*(1-z));
 line(-1020,0,1020,0,tar,6);
 for(int i=-4;i<5;i++){
 double x=i*202;int n=6+i;
 for(int j=1;j<10;j++)line(x+j*20.2,-9,x+j*20.2,9,tar,1.6,.58);
 disc(x,0,13,tar);
 if(i==2||i==-2){disc(x,0,77,tar);text(to_string(n),x,0,93,paper,fat,.5);}
 else text(to_string(n),x,94,74,n==7?coral:tar,fat,.5);}
 arcCopy(-404,404,-64,f,247,coral);
 flash({-404+808*f,-64-247*sin(f*M_PI)},47);
 if(u>4.35){
 double p=in(u,4.35,.31);oval(202,91,65,64,coral,10*p);
 badge(202,-50,.73,false,p);
 box(-401,-437,802,109,tar);text("跳过了 7",0,-379,82,bone,han,.5);blast(202,91,(u-4.58)/.74,306,coral);}
 pop();}
}

void switchType(double t,string a,string b,double u){
 push(960,497,-.04+.028*sin(t),.92+.08*in(u,0,.26));
 for(int j=-4;j<=4;j++){
 outlineType("PROOF   /   TEST",0,j*236+fract(u*.42)*236,264,white,.64,2);
 }
 double w=type(a,han,136).bounds.size.width+type(b,han,136).bounds.size.width+239;
 box(-w/2,-154,w,310,tar);
 double x=-w/2+69;
 text(a,x,0,136,white,han);
 textIn(b,-x,0,136,u-.19,coral,han,1);
 pop();
}
void bound(double t){
 double u=t-59.22,z=ease(2.78,3.25,u);
 bands(t,tar,.062);
 if(z<1){
 push(960,524,0,1+.8*z);fade(1-z);
 text("只要没到目标，就往前走",0,-313,88,tar,han,.5);
 for(int j=0;j<3;j++){
 int target=7+2*j;double y=j*204-130,dx=1385./(target-1),x0=-653;
 line(-755,y,812,y,tar,3,.62);
 for(int i=0;i<target;i++){
 double x=x0+dx*i;
 line(x,y-18,x,y+18,tar,2);
 text(to_string(i+1),x,y+61,32,tar,tech,.5);
 }
 int last=1;
 for(int step=0;step<4&&last<target;step++){
 int n=min(target,last*2);
 double f=ease(.04+.42*step+j*.13,.46+.42*step+j*.13,u);
 if(f>0){
 double x=x0+dx*(last-1),end=x0+dx*(n-1);
 arcCopy(x,end,y,f,88,coral);
 if(f<1)flash({mix(x,end,f),y-88*sin(M_PI*f)},28);}
 last=n;}
 badge(850,y,.68,true,in(u,1.96+j*.12,.23));}
 double h=in(u,.22,.48);
 box(754,-277,14,662*h,coral,.84);pop();}
 if(z>.005){
 box(0,72,W,H,paper,z);push(960,511,-.05,.72+.28*z);fade(z);
 for(int j=-5;j<=5;j++){
 vector<P> a;
 for(int i=-86;i<=86;i++){
 double x=15*i,y=69*j+71*sin(3*t+.005*x+j*.72);a.push_back({x,y});}
 path(a,j%2?coral:tar,j==0?5:2,.55);
 for(int i=0;i<9;i++){int n=int(fract(i/9.+t*.073+j*.12)*172);
 P p=a[n];text(to_string(1+(i+4)*13+j),p.x,p.y-20,25,tar,tech,.5,.69);}
 }
 box(-715,-246,1430,492,tar);rect(-692,-223,1384,446,bone,2);
 text("任意正整数",0,-101,161,bone,han,.5);
 text("n = 1, 2, 3, 4, 5, …",0,119,96,coral,tech,.5);
 pop();}
}
void why(double t){
 double u=t-66.21,f=ease(1.27,2.28,u),rise=ease(2.8,4.48,u),autoWrite=ease(4.67,5.81,u);
 bands(t,tar,.056);
 for(int m=0;m<6;m++){
 push(1417,503,t*.21-m*.08);
 double r=329+58*m;gaugeMarks(r,0,tau,100,tar,25,.6);oval(0,0,r,r,tar,1,.56);
 arc(0,0,r,-.7+m*.92,.17+m*.92,coral,6);pop();}
 int count=1+int(15*rise);
 for(int i=0;i<count;i++){
 double a=i/15.;
 double g=ease(2.8+1.4*a,3.14+1.4*a,u);
 double x=1438-105*a-111*(1-g)*a-189*autoWrite*(1-a);
 double y=515+191*rise-315*a-73*(1-g)*a;
 push(x,y,.101-.35*a,.87);
 CGContextScaleCTM(c,1,.99-.48*rise+.22*autoWrite);
 if(i+1<count){
 box(-309,-330,618,660,paper);rect(-309,-330,618,660,tar,3);
 for(int j=0;j<14;j++){disc(-293,-302+j*46,6,tar);line(-249,-302+j*46,136+rnd(j*9)*142,-302+j*46,tar,7,.55);}}
 else page(0,0,0,1,1,u>=4.79?u-4.79:u);
 pop();}
 if(autoWrite>0){
 double v=218+376*autoWrite;
 line(933,v,1716,v,tar,4);flash({1120+470*autoWrite,v},67);}
 box(48,193,831,637,paper,.98);
 tag("RATTLE  /  PROOF",97,255);
 if(u<2.95){
 textIn("数学证明",85,436,154,u);
 textIn("为什么是现在？",87,645,105,u-1.67,coral);}
 else if(u<4.79){
 textIn("写证明",87,428,168,u-2.94);
 textIn("很费工夫",90,656,145,u-3.31,coral);}
 else{
 textIn("AI 来帮忙",88,452,148,u-4.8);
 textIn("写证明",88,684,153,u-5.05,coral);}
}
void credits(double t){
 double u=t-83.21;
 if(t<86.46){
 bands(t,tar,.067);
 for(int j=0;j<19;j++){
 double y=314+j*18,z=485+121*sin(j*.28+t*3.);
 wire(-123,y,938,z,tar,1.8,.23);wire(938,z,2080,y,coral,2.2,.4);
 double x=-50+2020*fract(.56*t+j*.075);
 disc(x, mix(y,z,ease(0,978,960-abs(x-960))),4,coral,.87);}
 for(int i=0;i<4;i++){push(1534,489,t*.33+i*.06);oval(0,0,265+22*i,265+22*i,tar,1.9,.37);arc(0,0,266+22*i,.21,.83,coral,4);pop();}
 for(int i=0;i<3;i++){
 double x=384+i*575,q=in(u,.92*i,.43);
 if(q<=.001)continue;
 push(x,486-385*(1-q),.062*(i-1),.76*q);
 if(i<2)page(0,0,0,1,i,u-.94*i);
 else {
 disc(0,0,310,tar);
 for(int j=0;j<3;j++){push(0,0,u*(j-1.43));gaugeMarks(280-36*j,0,tau,88,bone,16,.84);
 arc(0,0,280-36*j,-1,1.7,coral,9);pop();}
 badge(0,0,3.28,true,in(u,2.43,.41));}
 pop();
 text(i==0?"AI 写代码":i==1?"AI 写证明":"机器检查证明",x,835,67,tar,han,.5,q);
 if(i>0)flash({x-293,495},47*(.32+kick(t)),coral);}
 }else{
 push(960,502,-.017*sin(4*t));
 for(int i=1;i<36;i++){
 double r=i*36+35*fract(t*.4);
 vector<P>pts;
 for(int j=0;j<=108;j++){
 double a=tau*j/108,d=r+33*cos(5*a+t*3+i*.15)+23*sin(a*3+t);
 pts.push_back({d*cos(a),.75*d*sin(a)});}
 path(pts,bone,i%5?1.6:3,.7);}
 for(int i:{-1,1}){
 double q=t*2.2+M_PI_2*i;
 for(int j=0;j<72;j++)disc(755*cos(q-.01*j),350*sin(q-.01*j),15-.2*j,tar,1-j/74.);
 flash({755*cos(q),350*sin(q)},56,white);}
 string s=t<87.45?"那人呢？":t<88.91?"我们得想清楚":"到底要它证明什么？";
 double now=t-(t<87.45?86.46:t<88.91?87.45:88.91);
 int sz=t<87.45?237:t<88.91?180:156;
 double w=type(s,han,sz).bounds.size.width;
 push(0,0,-.05,.925+.075*in(now,0,.24)+.09*jump(now));
 box(-w*.5-65,-158,w+154,350,tar);box(-w*.5-82,-175,w+154,350,bone);
 text(s,0,0,sz,tar,han,.5);
 if(t>=88.91){box(-w*.5,117,w*in(now,.08,.49),12,coral);spark(w*.5+62,-164,76,orange,t*1.9);}
 pop();
 if(t>=88.91){box(-505,288,1010,88,tar);text("Rattle    /    Anthropic 开源研究预览",0,332,45,white,han,.5);
 blast(0,0,(t-88.91)/.76,1082,bone,86);}
 pop();}
}
void plate(double t){
 bool alt=(t>=8.46&&t<23.71)||(t>=32.72&&t<34.47)||(t>=53.97&&t<55.71)||(t>=77.96&&t<79.38)||t>=86.46;
 box(0,0,W,H,alt?coral:paper);
 if(alt)glow(1590,336,976,0xffbe56,.56);else glow(1480,600,1040,0xffd6a7,.28);
 push();CGContextClipToRect(c,CGRectMake(0,72,W,1008));
 if(t<3.46)titleScene(t*1.28);
 else if(t<8.46)dossier(t);
 else if(t<16.2)odometer(t);
 else if(t<23.71)repeatFeed(t);
 else if(t<32.72)wall(t);
 else if(t<34.47)seven(t);
 else if(t<43.22)lanes(t<39.9?t-.5:39.4+(t-39.9)*.59);
 else if(t<48.96)skip(t);
 else if(t<53.97)lanes(t<51.45?41.46+(t-48.96)*1.51:t<53.02?45.22+(t-51.45)*1.44:47.5+(t-53.02)*1.25);
 else if(t<55.71)switchType(t,"测试","→ 证明",t-53.97);
 else if(t<59.22)stairs(48.69+(t-55.71)*1.05);
 else if(t<64.46)bound(t);
 else if(t<66.21)checkScene(4.44+(t-64.46)*.84);
 else if(t<72.71)why(t);
 else if(t<77.96)proof(56.96+(t-72.71)*.755);
 else if(t<79.38)meter(10.48+(t-77.96)*1.89);
 else if(t<83.21)throughput(13.17+(t-79.38)*1.28);
 else credits(t);
 pop();
 chapter(t,alt);voice(t);
 for(double q:{3.46,8.46,16.2,23.71,32.72,34.47,43.22,48.96,53.97,59.22,64.46,72.71,79.38,83.21})if(abs(t-q)<.133){
 double a=ease(q-.133,q+.133,t);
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
