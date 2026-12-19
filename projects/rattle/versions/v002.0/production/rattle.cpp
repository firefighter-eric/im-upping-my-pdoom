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
constexpr int totalFrames=1650;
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
 int ch=t<4.44?0:t<10.48?1:t<18.13?2:t<25.17?3:t<46.18?4:5;
 string labels[]={"RATTLE","VERIFICATION","DECOMPRESSION","OPTIMIZATION","ORDER","MULTIPLICITY"};
 box(0,0,1920,73,alt?coral:paper,.97);
 for(int i=0;i<4;i++)poly({{62.+12*i,49},{72.+12*i,23},{80.+12*i,23},{70.+12*i,49}},alt?white:coral,0);
 text("RATTLE    /    FIG. 0"+to_string(ch+1)+"   "+labels[ch],138,35,23,k,tech);
 for(int j=0;j<110;j++){
 double x=1012+j*6.1;box(x,30-(j%8==0?7:0),2,j%8==0?24:13,k,.28);}
 box(1012,26,665*t/55.,15,alt?white:coral);
 char tc[32];snprintf(tc,32,"00:%02d / 00:55",int(t));text(tc,1856,35,23,k,tech,1);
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
 text("跑得有多快？",0,187,91,bone,han,.5);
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
 double d=u<2.56?u:u<4.65?u-2.56:u-4.65;
 string q=u<2.56?"AI 提速了":u<4.65?"算法更好？":"少干了点活？";
 push(950,316,.05*sin(u*1.4),.92+.08*in(d)+.16*exp(-7*d));
 auto w=type(q,han,176).bounds.size.width;
 for(int i=0;i<3;i++){push(-.5*w-53,(-139+i*9),-.013);box(0,-4,w+106,240,i==2?tar:i==0?white:blood);pop();}
 textIn(q,0,-13,176,d+.12,white,han,.5);pop();
 if(u>4.8){double v=ease(4.8,6.3,u);for(int j=0;j<7;j++){
 double s=fract(.29*u+j*.156);push(1930-2280*s,682+210*sin(j*13.47),.54-s, .5+.9*rnd(j));
 if(abs(s-.48)>.27){box(-83,-101,166,202,paper);text("?",0,0,151,tar,fat,.5);hatch(-83,78,166,22,orange);}pop();}}
}
void roller(double x,double y,double r,double rot){
 push(x,y,rot);disc(0,0,r,tar);disc(0,0,r-8,bone);gaugeMarks(r-14,0,tau,43,tar,17);
 disc(0,0,r*.69,tar);disc(0,0,r*.57,paper);for(int i=0;i<5;i++){
 push(0,0,i*tau/5);disc(r*.39,0,r*.081,tar);pop();}
 disc(0,0,.25*r,coral);screw(0,0,r*.13);pop();}
void belt(double t,double y,double velocity=1){
 double scroll=t*velocity*91.;push(0,y);
 box(-140,-26,2290,199,bone);line(-100,143,2140,143,tar,7);
 for(int i=0;i<19;i++)roller(-42+i*116,66,55,scroll/55.);
 for(int j=0;j<2;j++){
 box(-120,j*156-35,2200,35,tar);
 for(int i=0;i<40;i++){
 double x=62*i-130+fmod((j?-1:1)*scroll,62.);
 box(x,j*156-31,55,20,j?steel:paper);box(x+6,j*156-27,7,12,tar);
 }}
 for(int i=0;i<8;i++){double x=277*i-45;box(x,16,38,140,tar);screw(x+19,40,11);screw(x+19,130,11);}
 pop();}
void housing(double t){
 bands(t,tar,.059);
 for(int d:{-1,1}){
 push(d==1?0:1920,0);CGContextScaleCTM(c,d,1);
 for(int j=0;j<7;j++){
 double x=25+24*j;path({{x,65},{x,285.-j*10},{x+95,380.-j*10},{x+95,504}},tar,2,.54);disc(x+95,504,5,coral);}
 box(-34,416,210,316,pale);rect(-34,416,210,316,tar,2);hatch(1,427,163,32,coral,13);
 cog(2,555,128,t*.7,32,tar,bone);cog(136,452,64,-1.4*t,16,coral,bone);
 cog(133,668,59,-1.4*t,16,tar,bone);
 pop();}
}
void billet(double x,double y,int digit,double scale,double angle,double light=0){
 if(scale<.006)return;
 push(x,y,angle,scale);
 int face=digit==3?coral:paper,fg=digit==3?white:tar;
 for(int j=8;j>0;j--)box(-103-j,132+j,236+2*j,18,tar,.026);
 vector<P> A={{-119,-106},{-100,-126},{99,-126},{119,-106},{119,106},{99,126},{-100,126},{-119,106},{-119,-106}};
 for(int i=4;i>=0;i--){push(3.5*i,5*i);poly(A,i?i==4?tar:digit==3?rust:steel:face,0);poly(A,tar,i?1.4:3);pop();}
 hatch(-98,133,204,10,bone,10,.72);
 for(int i:{-1,1})for(int j:{-1,1})screw(95*i,101*j,6,fg);
 text(to_string(digit),0,-8,202,fg,fat,.5);
 for(int j=0;j<13;j++)box(-52+8*j,92,2+rnd(7*j)*4,12,fg,.86);
 if(light>0){rect(-132,-138,280,300,coral,5,light);glow(0,0,217,orange,.21*light);spark(115,-114,42*light,orange,angle);}
 pop();}
void aperture(double x,double y,double r,double t,double blink){
 push(x,y,0,r/174.);
 disc(0,0,177,tar);disc(0,0,170,paper);disc(0,0,136,tar);
 push(0,0,t*.6);gaugeMarks(167,0,tau,96,tar,27);
 for(int i=0;i<8;i++){push(0,0,i*tau/8);screw(151,0,7);pop();}
 pop();
 push(0,0,-.33*t+blink);
 for(int j=0;j<16;j++){push(0,0,j*tau/16);double w=71-47*blink;
 poly({{w,0},{112,-69},{130,-29},{w+1,33},{w,0}},j%2?coral:0xff7624,0);
 line(w,0,112,-69,tar,2);pop();}
 pop();disc(0,0,77-43*blink,tar);oval(0,0,66-43*blink,66-43*blink,white,2);
 disc(17*sin(t*4),-8,21,white);disc(-20,-25,8,bone);pop();}
void scanner(double x,double y,double t,double r){
 push(x,y);for(int i=-1;i<=1;i++){box(34*i-10,-700,20,674,tar);box(34*i-8,-700,8,672,steel);}
 box(-109,-178,218,111,paper);rect(-109,-178,218,111,tar,4);hatch(-99,-165,198,35,tar,11);
 aperture(0,0,r,t,pow(cos(3*t),14));pop();}
void stamp(double x,double y,string s,bool ok,double u){
 if(u<=0)return;
 double a=ease(0,.14,u);int k=ok?coral:tar;blast(x,y,(u-.12)/.56,359,k,45);
 push(x,y,-.105+.017*sin(6*u),1+.78*(1-a)-.09*jump(u-.12));fade(a);
 double w=type(s,han,62).bounds.size.width+163;
 box(-w/2,-59,w,119,paper);rect(-w/2,-59,w,119,k,6);rect(-w/2+9,-50,w-18,100,k,2);
 badge(59-w/2,0,.64,ok,1,k);text(s,38,0,62,k,han,.5);
 for(int i=0;i<120;i++)disc((rnd(i+80)-.5)*w,(rnd(i+3)-.5)*116,1.+rnd(i*7)*2,paper,.77);pop();}
void input(double t){
 double u=t-25.17;double close=ease(27.88,28.47,t);
 push(960,636,.058*(1-in(u))-.07*close,1+.16*(1-in(u))+.82*close);push(-960,-636);
 housing(t);belt(t,743);
 for(int i=0;i<4;i++){
 double x=416+i*357;
 double j=t-array<double,4>{26.02,26.4,26.7,27.07}[i];
 wire(x-41,-10,x-92,274,tar,4,.87,84);
 wire(x+24,-10,x+69,274,coral,6,.82,-92);
 double b=ease(-.52,-.13,j)-ease(.04,.62,j);
 push(x,178+98*b);
 box(-78,-59,156,110,tar);hatch(-69,-47,138,41,white,11);
 for(int d:{-1,1}){
 push(d*59,51,-d*(.08+.29*ease(-.1,.22,j)));
 poly({{-11,0},{12,0},{12,58},{-9,81},{-17,70},{-11,49},{-11,0}},coral,0);
 screw(0,6,8);pop();}
 pop();
 double p=in(j,-.36,.46);
 billet(x,558+44*jump(j)-695*(1-ease(-.38,0,j)),array<int,4>{3,1,3,2}[i],p*1.03,.18*(1-p),.5*exp(-abs(j)*6));
 blast(x,687,j/.44,160,orange,24);
 }
 pop();pop();
 if(u<.86){double s=1-ease(.43,.86,u);push(960,465,0,s);box(-519,-134,1038,268,coral);text("从小到大",0,0,202,white,han,.5);pop();}
}
void inspect(double t){
 double u=t-28.47;
 for(int j=0;j<58;j++){double a=tau*j/58;
 line(960+268*cos(a),494+268*sin(a),960+1210*cos(a),494+1210*sin(a),white,j%2?1:3,.42);}
 push(960,430,0,1+1.75*(1-in(u))+.8*ease(1.15,1.57,u));
 cog(0,0,328,t*.33,64,tar,coral);
 aperture(0,0,257,t,.71*exp(-pow((u-.56)*9,2)));
 dialText("INSPECTOR    /    ORDER CHECK    /    INSPECTOR",380,-1.9+.29*u,32,white,.075);pop();
 push(966,795,-.066,1+.06*jump(u-.31));
 box(-522,-96,1044,193,tar);textIn("你当检查员",0,0,155,u-.18,white,han,.5);pop();}


double pos(double v){return 403+368*v;}
void lineOne(double t){
 double u=t-30.04;
 double a=ease(30.32,31.03,t),b=ease(31.09,31.77,t),d=ease(31.84,32.58,t);
 double squeeze=ease(42.78,43.34,t);
 double e=ease(37.04,37.55,t);
 double x=pos(0)+206;
 if(t<33)x=mix(1801,pos(0),ease(30.05,32.87,t));
 else if(t<36.7)x=pos(ease(33.24,33.72,t)+ease(33.85,34.36,t)+ease(34.57,35.14,t));
 else x=pos(3-3*ease(37.46,38.31,t)+ease(38.48,39.09,t)+ease(39.28,39.84,t)+1.5*ease(41.31,42,t));
 push(960,535,-.03*exp(-u*3),1+.2*(1-in(u))+.72*e-.72*ease(37.65,38.26,t)+squeeze*.95);
 push(-960-441*(e-ease(37.65,38.26,t)),-535);
 housing(t);
 belt(t,759,.51);
 if(t>=32.68){
 double f=in(t,32.68,.31)*(1-ease(41.4,41.91,t));
 push(x,242-675*(1-f));poly({{-30,69},{-166,466},{167,466},{30,69}},orange,0,.14);
 line(-164,466,164,466,coral,5,.86);pop();scanner(x,242-675*(1-f),t,94);}
 double loc[]={a+d,1-a,2+b,3-b-d};
 double h[]={-sin(a*M_PI)-sin(d*M_PI),sin(a*M_PI),-sin(b*M_PI),sin(b*M_PI)+sin(d*M_PI)};
 for(int i=0;i<4;i++){
 double j=loc[i],cx=pos(j);
 double vanish=i==2?e:ease(42.01+.19*(2-j),42.38+.19*(2-j),t);
 double read=exp(-pow((cx-x)*.012,2))*ease(32.74,33,t)*(1-ease(41.35,41.57,t));
 double k=.92+.08*read-.115*abs(h[i]);
 if(vanish>.001){push(cx,546);
 for(int n=0;n<4;n++){push(0,0,n*M_PI_2);path({{81,-111},{111,-111},{111,-81}},tar,3,.48);pop();}
 for(int m=0;m<68&&vanish<1;m++){
 double z=rnd(72*i+m),l=rnd(300+m)*214-107;
 double vx=l+vanish*(90+247*z),vy=175*rnd(20+m)-95-(60+300*rnd(m+284))*sin(vanish*3.14)+70*vanish;
 push(vx,vy,m+10*z*vanish);box(-9,-6,9+17*z,6+11*z,m%3?coral:tar,sin(M_PI*vanish));pop();}
 pop();}
 double shift=sin(M_PI*vanish);
 billet(cx+55*vanish,582+116*h[i]-82*abs(h[i])-12*read-83*shift,array<int,4>{3,1,3,2}[i],k*(1-vanish),h[i]*.05+.58*vanish,read);
 }
 for(int i=0;i<3;i++){
 double begin=t<37.62?array<double,3>{33.66,34.29,35.06}[i]:array<double,3>{39.03,39.75,99}[i];
 double z=in(t,begin,.26)*(1-ease(41.54,42.1,t));
 if(t>=36.7&&t<37.62)z*=1-ease(36.7,37.05,t);
 if(z>.001){push(pos(i+.5),581,0,z);disc(0,0,43,coral);poly({{15,-22},{-16,-6},{15,9}},white,5);line(-16,21,15,21,white,5);pop();}}
 if(t>37.38&&t<38.05){
 push(1506,578,-.085,.7);tag("3   -1",-100,0,tar,paper,40);pop();}
 if(t<36.7)stamp(950,818,"通过",true,t-35.95);
 else if(t<41.33)stamp(950,818,"也通过",true,t-40.52);
 pop();pop();
 if(t<32.68){
 box(0,80,W,182,paper,.97);
 tag("01",259,176,coral,white,49);
 textIn("从左往右，数字不能变小",398,174,96,u);
 }else{
 box(0,88,185,128,paper);tag("01",65,138,coral,white,31);text("检查顺序",62,197,36,tar,han);
 }
}
void voidScene(double t){
 double u=t-43.33;
 push(960,530,-.08+.05*u,1+.44*exp(-8*u));
 double a=ease(.06,1.26,u);
 for(int i=0;i<33;i++){
 double f=fract(i/33.+u*.17),r=174+1232*pow(f,2.11);
 push(0,0,(.71+.17*sin(u*3))*(1-f)+.04*u);
 pill(-1.36*r,-r,2.72*r,2*r,.23*r,i%6?tar:coral,.55,-1,i%6?1.65:4);
 pop();}
 for(int i=0;i<46;i++){double q=i*tau/46+u*.32;double r=320+570*fract(i*.618-u*.35);
 push(1.26*r*cos(q),r*sin(q),q+u,1.);text(i%3?"3":i%2?"1":"2",0,0,35+(i%4)*17,coral,fat,.5);pop();}
 box(-497,-202,994,404,paper);rect(-497,-202,994,404,tar,4);
 for(int d:{-1,1}){push(369*d,0);poly({{-57.*d,-141},{0,-141},{0,141},{-57.*d,141}},tar,29);pop();}
 text("空序列",0,-30,104,tar,han,.5);text("0   ELEMENTS",0,91,31,blood,tech,.5);
 if(u>.22){push(219,176,-.18,1.55);stamp(0,0,"还是通过！",true,u-.22);pop();}
 pop();}
void paperTrail(double t){
 double u=t-46.18;
 double reveal=ease(47.98,48.71,t);
 double remove=ease(51.57,52.32,t);
 push(960,501,-.075*(1-reveal),1+.45*(1-in(u)));
 push(-960,-501);
 for(int j=0;j<2;j++){
 push(960,515,.045-j*.091);box(-816,-395,1632,811,j?steel:tar);rect(-816,-395,1632,811,tar,2);pop();}
 box(132,103,1656,804,bone);rect(132,103,1656,804,tar,3);
 for(int d:{-1,1}){
 double x=960+d*779;line(x-d*39,104,x-d*39,905,tar,2);
 for(int i=0;i<17;i++)disc(x,138+i*46,11,tar);}
 tag("02",266,208,tar,white,41);
 textIn("每个数出现的次数不变",404,201,87,u+.06,tar);
 line(266,290,1654,290,tar,3);
 if(t<48.6){
 double f=1-ease(48.14,48.6,t);
 push(960,582,0,f);for(int i=-1;i<=1;i++)if(i)outlineType("COUNT",0,155*i,270,coral,.71);
 box(-640,-124,1280,249,bone);text("计数",0,-3,215,tar,han,.5);pop();}
 if(reveal>0){
 push();fade(reveal);
 int dst[]={2,0,3,1};
 for(int j=0;j<2;j++){
 double yy=419+j*324;tag(j?"OUT":"IN ",254,yy,j?tar:coral);
 for(int i=0;i<4;i++)rect(466+i*284,yy-84,174,172,tar,2,.38);
 }
 double duration=1.2;
 for(int i=0;i<4;i++){
 double x=551+284*i,y=551+284*dst[i],prog=ease(49.5+.11*i,49.5+.11*i+duration,t);
 int col=(i%2)?tar:coral;
 auto point=[&](double f)->P{return {mix(x,y,ease(0,1,f)),501+153*f};};
 vector<P> b;
 for(int j=0;j<=40;j++)b.push_back(point(j/40.*prog));
 path(b,bone,16);path(b,col,7,1-remove);
 if(prog>.02&&prog<1)flash(point(prog),32);
 double shine=(i%2==0)?ease(48.8,49.25,t):0;
 billet(x,410,array<int,4>{3,1,3,2}[i],.58*in(u,.95+i*.06),0,shine);
 billet(y,736,array<int,4>{3,1,3,2}[i],.58*in(prog,.74,.26)*(1-remove),0,shine);
 if(remove>0){line(y-52,685,y+52,789,blood,6,remove);line(y-52,789,y+52,685,blood,6,remove);}
 }
 pop();}
 if(t>52.45){push(974,581,-.055,1.5);stamp(0,0,"数量不符",false,t-52.52);pop();}
 pop();pop();}
void plate(double t){
 bool alt=(t>=10.48&&t<13.17)||(t>=18.13&&t<25.17)||(t>=28.47&&t<30.04)||(t>=46.18);
 box(0,0,W,H,alt?coral:paper);
 if(alt)glow(1590,336,976,0xffbe56,.58);else glow(1480,600,1040,0xffd6a7,.28);
 push();CGContextClipToRect(c,CGRectMake(0,72,W,1008));
 if(t<4.44)titleScene(t);else if(t<10.48)checkScene(t);else if(t<13.17)meter(t);
 else if(t<18.13)throughput(t);else if(t<25.17)landscape(t);else if(t<28.47)input(t);
 else if(t<30.04)inspect(t);else if(t<43.33)lineOne(t);else if(t<46.18)voidScene(t);else paperTrail(t);
 pop();
 chapter(t,alt);voice(t);
 // Shutter leaves travel with the transport. The other cuts hit the musical accents directly.
 for(double q:{4.44,13.17,25.17,46.18})if(abs(t-q)<.195){
 double a=ease(q-.194,q+.194,t);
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
 Studio(){for(int i=0;i<65536;i++)grain[i]=int(rnd(i*37)*7);}
 void frame(int f,Pixels &out){
 for(int i=0;i<4;i++){c=layers[i].ctx;plate(max(0.,(f+(i-1.5)*.05)/30.));CGContextFlush(c);}
 for(int i=0;i<N;i++){
 int g=grain[(i*31+f*277+77*(i/PW))&65535]-3;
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
