#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#import <simd/simd.h>
#include "MetalHistory.h"
#include <string>
#include <map>
#include <vector>
#include <array>
#include <algorithm>
#include <chrono>
#include <cmath>
#include <cstdio>
using std::string;
using std::vector;
using std::min;
using std::max;
using F=simd_float4;
using P=simd_float3;
using M=simd_float4x4;
constexpr float rad=M_PI/180.;
constexpr int artW=1280,artH=720,temporal=1,totalFrames=5837,fps=60;
// lockTo, arrival, pulse envelopes and title fades were authored in
// 30 Hz frame units. Keep this reference independent of delivery fps.
constexpr float designRate=30.f;
constexpr float cadence=float(fps)/designRate;
static_assert(cadence==2.f && fps==60 && temporal==1);
int pixelScale=3,W=artW*3,H=artH*3;
constexpr float shutter=.40f;
const M I=matrix_identity_float4x4;
M operator*(M a,M b){return simd_mul(a,b);}
F operator*(M a,F b){return simd_mul(a,b);}
float sqf(float x){return x*x;}
float sat(float u){return std::clamp(u,0.f,1.f);}
float mix(float a,float b,float u){return a+(b-a)*u;}
float sm(float a,float b,float u){float x=sat((u-a)/(b-a));return x*x*(3-2*x);}
float ease(float u){u=sat(u);return u*u*u*(u*(u*6-15)+10);}
float ramp(float a,float b,float u){return ease((u-a)/(b-a));}
float bell(float u,float w){return expf(-u*u/(w*w));}
float expmix(float a,float b,float u){return a*powf(b/a,u);}
M T(float x,float y,float z){M m=I;m.columns[3]={x,y,z,1};return m;}
M S(float x,float y,float z){M m=I;m.columns[0].x=x;m.columns[1].y=y;m.columns[2].z=z;return m;}
M X(float a){return simd_matrix4x4(simd_quaternion(a*rad,P{1,0,0}));}
M Y(float a){return simd_matrix4x4(simd_quaternion(a*rad,P{0,1,0}));}
M Z(float a){return simd_matrix4x4(simd_quaternion(a*rad,P{0,0,1}));}
P point(M m,P p){return (m*simd_make_float4(p,1)).xyz;}
M pivot(P p,M r){return T(p.x,p.y,p.z)*r*T(-p.x,-p.y,-p.z);}
struct Lens{F eye,ax,ay,az,info,fx,misc,design,ink,stage,boxA,boxB,punch,trace;};
struct Jet{F base,tip,a;};
struct Object{
 string key;M poses[96];
 F spread{},axis{};
 void explode(float amount,float along,float outward,float random,float tilt=.4f,float height=0,float stagger=.55f,float mode=0){
  spread={amount,along,outward,random};axis={tilt,height,stagger,mode};
 }
};
struct Sweep {float from,to,gain;};
struct Cut{int beat,start,end;string tag;vector<Sweep> ramps;};
struct Label{string name,sub,stat,caption;int pos=0;};
struct Chapter{int start,end;string title;};
vector<Chapter> chapters;
vector<Cut> cuts;
// beatF and frameBeat retain the rig's legacy cue keys. Music time itself
// advances at 150 BPM, with separate maps for heard pulses and offbeats.
std::map<int,int> beatF,frameBeat,musicF,pulseAtFrame;
std::map<int,float> attackStrength;
std::map<string,vector<P>> hubs;
std::map<string,vector<float>> energy;
std::map<int,float> ticks;
std::map<int,int> accents;
int mark(int beat,int quarter=2){
 auto it=accents.find(beat*4+quarter);
 return it==accents.end()?roundf(mix(beatF.at(beat),beatF.at(beat+1),quarter*.25)):it->second;
}
float plate(int id);
void loadData(NSString* base){
 auto json=[&](NSString* n)->NSDictionary*{return [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[base stringByAppendingPathComponent:n]] options:0 error:nil];};
 NSDictionary* listing=json(@"chapters.json");
 if([listing[@"fps"] intValue]!=fps||[listing[@"frames"] intValue]!=totalFrames)abort();
 for(NSDictionary* row in listing[@"chapters"]){
  int a=[row[@"frame"] intValue],b=[row[@"end_frame"] intValue];
  if(a!=(chapters.empty()?0:chapters.back().end)||b<=a||![row[@"title"] length])abort();
  chapters.push_back({a,b,[row[@"title"] UTF8String]});
 }
 if(chapters.empty()||chapters.back().end!=totalFrames)abort();
 NSDictionary* music=json(@"score.json");
 for(NSDictionary* row in music[@"events"]){
  Cut c={[row[@"beat"] intValue],[row[@"frame"] intValue],[row[@"end_frame"] intValue],[row[@"scene"] UTF8String],{}};
  float total=0;
  for(NSArray* r in row[@"ramps"]){
   Sweep s={[r[0] floatValue],[r[1] floatValue],[r[2] floatValue]};
   if(s.from<c.start||s.to>c.end||s.from>=s.to||s.gain<=0.f)abort();
   c.ramps.push_back(s);total+=s.gain;
  }
  if(c.ramps.empty()||total>=1.f)abort();
  cuts.push_back(c);
 }
 for(NSDictionary* row in music[@"beats"])beatF[[row[@"id"] intValue]]=[row[@"frame"] intValue];
 for(NSDictionary* row in music[@"transients"]){
  int f=[row[@"frame"] intValue],n=[row[@"beat"] intValue]*4+[row[@"quarter"] intValue];
  accents[n]=f;
 }
 for(NSDictionary* row in music[@"pulses"]){
  int f=[row[@"frame"] intValue],n=[row[@"pulse"] intValue];musicF[n]=f;pulseAtFrame[f]=n;
 }
 for(NSDictionary* row in music[@"attacks"]){
  int f=[row[@"frame"] intValue];
  ticks[f]=sat([row[@"flux"] floatValue]/166.f);
  attackStrength[f]=sat(max([row[@"bass"] floatValue]/388.f,.75f*ticks[f]));
 }
 for(auto [id,frame]:beatF)frameBeat[frame]=id;
 for(NSArray* row in music[@"envelope"]){energy["bass"].push_back([row[0] floatValue]);energy["attack"].push_back([row[1] floatValue]);}
 NSDictionary* layouts=json(@"engine-layouts.json")[@"positions"];
 for(NSString* key in layouts)for(NSArray* row in layouts[key])hubs[[key UTF8String]].push_back(P{[row[0] floatValue],0,[row[1] floatValue]});
 if(cuts.empty()||cuts.back().end!=totalFrames||energy["bass"].size()!=totalFrames||hubs["super-heavy-b23"].size()!=33)abort();
}
struct Shot{
 Lens l={};vector<Object> objects;vector<Jet> jets;Label label;
 int frame;Cut cut;float t,u,travel,phase,beat,hit,power,accent,speed,roll,progress;
 string callA,callB;int aux=0;
 string headline,copy,figure,legend;int placement=0;
 bool hero=false;
 bool suspend();
 void race(M axis,float radius,float spread);
 float tick=0,slip=0,kick=0;
 float arrive(float end,float duration)const{
  if(end<=cut.start)return 1.f;
  return ramp(max(float(cut.start),end-duration*cadence),end,t*fps);
 }
 float jetClock()const{
  if(cut.beat==28||cut.beat==78||cut.beat==174){
   // The moving gas uses the same continuous ramp as the dolly. Preserve
   // a small real-time component even while the lens dwells on the rim.
   return (cut.start+(cut.end-cut.start)*mix(u,travel,.74f))/float(fps);
  }
  return l.info.x;
 }
 float lockTo(int idx,float duration=12,int phase=0)const{
  float end=phase?mark(idx,phase):beatF.at(idx);return arrive(end,duration);
 }
 void type(string name,string cn,string stat="",string small="",int pos=0){
  label={};headline=name;copy=cn;figure=stat;legend=small;placement=pos;
 }
 Shot(int i,float dt,int n=0){
  aux=n;
  frame=i;t=(i+dt)/float(fps);
  for(auto& c:cuts)if(c.start<=i&&i<c.end)cut=c;
  u=sat((i+dt-cut.start)/(cut.end-cut.start));
  // Geometry and cameras share this integral. The original music clock
  // remains available as t, the linear shot fraction as u.
  travel=u;
  for(auto& r:cut.ramps)travel+=r.gain*(ramp(r.from,r.to,i+dt)-u);
  auto it=frameBeat.upper_bound(i);
  int now=it==frameBeat.begin()?-10:std::prev(it)->first,next=it==frameBeat.end()?totalFrames+8:it->first;
  beat=(it==frameBeat.begin()?-1:std::prev(it)->second)+sat((i+dt-now)/(next-now));
  auto musicIt=pulseAtFrame.upper_bound(i);
  int first=musicIt==pulseAtFrame.begin()?-2:std::prev(musicIt)->first;
  int last=musicIt==pulseAtFrame.end()?totalFrames:musicIt->first;
  phase=sat((i+dt-first)/(last-first));
  power=energy["bass"][i];accent=energy["attack"][i];
  auto accentIt=attackStrength.upper_bound(i);
  float pulseGain=0;
  if(accentIt!=attackStrength.begin()){
   auto onset=std::prev(accentIt);
   pulseGain=onset->second*expf(-.48/cadence*max(0.f,i+dt-onset->first));
  }
  hit=max(pulseGain,expf(-phase*9)*(.12f+.54f*power+.19f*accent));
  speed=.78*travel+.22*u;
  progress=.64*travel+.36*ease(u);
  roll=0;
  l.info={t,.16f*t+.68f*speed,0,0};l.fx={2,0,hit,1};l.misc={2.6f,0,0,0};
  objects.reserve(64);
  if(suspend()){
   hero=true;
   if(cut.beat==14||cut.beat==38){
    if(aux==3)plateScene();
    else l.punch.z=.431;
   }
   return;
  }
  scene();
  int id=cut.beat;
  // A whip starts only in the last fractions of a beat. The lettering stays locked.
  bool macro=id==1||id==4||id==20||id==46||id==68||id==92||id==106||id==114||id==124||id==142||id==146||id==156||id==227;
  bool sweep=id==14||id==24||id==38||id==62||id==110||id==126||id==150;
  bool action=id==28||id==73||id==78||id==137||id==174||id==178||id==182||id==186||id==210||id==218;
  float pre=ramp(cut.end-18,cut.end+6,i+dt);
  if(macro||sweep||id==190||id==204){
   float dir=(id%4==0?-1:1);
   float rot=(macro?8:4)*dir*pre*rad;
   P right=l.ax.xyz,up=l.ay.xyz;
   l.ax.xyz=right*cosf(rot)+up*sinf(rot);
   l.ay.xyz=up*cosf(rot)-right*sinf(rot);
   l.ax.w*=1+(macro?.32:.105)*pre;
   if(macro)l.ay.w+=dir*pre*.108;
  }
  if(action){
   float impulse=(.35+.65*hit)*(.63+.37*accent);
   l.ay.w+=.0042*impulse*(sinf(77*t)+sinf(45*t));
   l.az.w+=.0054*impulse*(cosf(88*t)+sinf(57*t));
   l.ax.w*=1.+.008*hit;
  }
  bool drawing=id==24||id==38||id==62||id==110||id==150;
  if(drawing){
   float phase=beat-id;
   l.design={1,sm(.17f,1.56f,phase),1-sm(1.32f,1.60f,phase),0};
  }
  if(id==146||id==156||id==4||id==124||id==227){
   l.design={2,sm(.035,.97,u),sm(.01,.09,u)*(1-sm(.90,1,u)),0};
  }
  if(id==118||id==114)l.design.w=1;
  auto pulse=ticks.upper_bound(frame);
  if(pulse!=ticks.begin()){
   auto prev=std::prev(pulse);
   tick=prev->second*expf(-max(t*fps-prev->first,0.f)*.46/cadence);
  }
  kick=max(pulseGain,expf(-phase*9)*sat(power*.9f+.12f));
  slip=ramp(cut.end-16,cut.end+4,t*fps);
  direct();
  if(aux==3)plateScene();
  else if(aux)secondary();
  else l.punch.z=plate(id);
 } 
 void plateScene();
 void direct();
 void secondary();
 void detail(int channel,float x,float y,float w,float h,string caption){
  F rect={x,y,w,h};
  if(channel==1){l.boxA=rect;callA=caption;}else{l.boxB=rect;callB=caption;}
 }
 void print(float blend,float x=1.7,float tilt=0,float brightness=.18){
  l.ink={blend,x,tilt,brightness};
 }
 void clearView(){
  objects.clear();jets.clear();label={};
  l.info.w=0;l.design={};l.ink={};l.fx={2,0,hit,1};l.stage={};l.punch={};
 } 

 Object& add(string name,M m=I){
  objects.emplace_back();Object& obj=objects.back();obj.key=name;for(auto& q:obj.poses)q=m;return obj;
 }
 void camera(P target,float height,float azimuth,float elevation,float bank=0,float zoom=2.6,float dx=0,float dy=0,float dof=0,float focus=0){
  M basis=Y(azimuth)*X(-elevation)*Z(bank);
  P x=basis.columns[0].xyz,y=basis.columns[1].xyz,z=basis.columns[2].xyz;
  l.eye=simd_make_float4(target+height*zoom*z,height);
  l.ax=simd_make_float4(x,zoom);l.ay=simd_make_float4(y,dx);l.az=simd_make_float4(-z,dy);
  l.misc={zoom+focus/height,dof,0,0};
 }
 #include "plumes.h"
 void falcon(Object& o,int section,M m,float legs,float fins){
  int base=section*32;float side=section==0?0:section==1?-4.25f:4.25f;
  for(int i=0;i<32;i++)o.poses[base+i]=m;
  for(int i=0;i<4;i++){
   float a=45+90*i,tilt=legs*2.22f;
   M local=T(side,0,0)*Y(a),inv=Y(-a)*T(-side,0,0);
   o.poses[base+8+i]=m*local*pivot(P{0,3.4f,1.84f},X(tilt/rad))*inv;
   o.poses[base+12+i]=m*local*pivot(P{0,section?40.50f:40.88f,1.992f},X(fins*90))*inv;
   float z=1.84+6.2*sin(tilt)+.2*cos(tilt)-2.02,y=3.4+6.2*cos(tilt)-.2*sin(tilt)-7.5;
   o.poses[base+16+i]=m*local*pivot(P{0,7.5f,2.02f},X(atan2f(z,y)/rad)*S(1,hypotf(z,y)/2.1f,1))*inv;
  }
 }
 void hideTop(Object &o){
  for(int j=1;j<=3;j++)o.poses[j]=T(0,-5000,0)*S(0,0,0);
 }
 void stack(M m,float gap=0){add("boost",m);add("ship",m*T(0,72.3+gap,0));}
 void family(float delta);
 void scene();
};
#include "shots.h"
#include "plates.h"
#include "timing.h"
#include "direction.h"
#include "graphics.h"
struct Model{id<MTLBuffer> vertices,indices;unsigned count;id<MTLBuffer> parts;unsigned lines,offset;};
id<MTLDevice> device;
id<MTLCommandQueue> queueGPU;
id<MTLRenderPipelineState> dustPipe,skyPipe,modelPipe,firePipe,linePipe;
id<MTLDepthStencilState> depthState;
hybrid::History history;
bool live=false,isolated=false,singleRegion=false;
int bytesPerPixel=8;
int shutterSamples=temporal;
unsigned resets=0;
double totalGPU=0,peakPassMs=0;
uint64_t submissions=0;
FILE* timingLog=nullptr;
id<MTLTexture> guides[3],attributes[3],partialGuide[3],partialColor;
id<MTLComputePipelineState> guidePipe,warpPipe,sumPipe,compPipe,lightPipe,shutterPipe,surfacePipe;
id<MTLTexture> tempered,negative;
id<MTLTexture> eddy,sceneTex,msaaTex,depthTex,accumTex,overlay,detailA,detailB,engraving;
id<MTLBuffer> output,spare;
dispatch_queue_t writer;
std::map<string,Model> models;
NSString* cache;
void setup(NSString* shader){
 device=MTLCreateSystemDefaultDevice();queueGPU=[device newCommandQueue];
 if(!device.supportsRaytracingFromRender||device.argumentBuffersSupport<MTLArgumentBuffersTier2)abort();
 NSError* error=nil;
 NSString *source=[NSString stringWithContentsOfFile:shader encoding:NSUTF8StringEncoding error:nil];
 for(NSString *file in @[@"optics.metal",@"surfaces.metal",@"combustion.metal",@"MetalGuides.metal",@"MetalShutter.metal"]){
  NSString *src=[NSString stringWithContentsOfFile:[[shader stringByDeletingLastPathComponent] stringByAppendingPathComponent:file] encoding:NSUTF8StringEncoding error:&error];
  if(!src){NSLog(@"%@",error);exit(2);}
  source=[source stringByReplacingOccurrencesOfString:[NSString stringWithFormat:@"// import %@",file] withString:src];
 }
 // Only the real-time monitor uses RGBA8. All delivery passes, including
 // subviews, material rays and typography, run at native UHD resolution.
 source=[[NSString stringWithFormat:@"#define PIXELS_PER_POINT %d.0f\n#define MONITOR_OUTPUT %d\n#define LIGHTING_CONTROL %d\n",pixelScale,live?1:0,isolated?1:0] stringByAppendingString:source];
 auto options=[MTLCompileOptions new];
 options.languageVersion=MTLLanguageVersion3_2;
 id<MTLLibrary> lib=[device newLibraryWithSource:source options:options error:&error];
 if(!lib){NSLog(@"%@",error);exit(2);}
 auto make=[&](NSString* v,NSString* f,bool additive){
  MTLRenderPipelineDescriptor* d=[MTLRenderPipelineDescriptor new];
  d.vertexFunction=[lib newFunctionWithName:v];if(f)d.fragmentFunction=[lib newFunctionWithName:f];
  d.rasterSampleCount=live?1:4;
  for(int n=1;n<=3;n++){
   d.colorAttachments[n].pixelFormat=MTLPixelFormatRGBA16Float;
   if(![f isEqualToString:@"material"])d.colorAttachments[n].writeMask=MTLColorWriteMaskNone;
  }
  auto a=d.colorAttachments[0];a.pixelFormat=f?MTLPixelFormatRGBA16Float:MTLPixelFormatInvalid;
  if(additive){a.blendingEnabled=YES;a.sourceRGBBlendFactor=MTLBlendFactorOne;a.destinationRGBBlendFactor=MTLBlendFactorOne;a.writeMask=MTLColorWriteMaskRed|MTLColorWriteMaskGreen|MTLColorWriteMaskBlue;}
  d.depthAttachmentPixelFormat=MTLPixelFormatDepth32Float;
  NSError* e=nil;id<MTLRenderPipelineState> pipeline=[device newRenderPipelineStateWithDescriptor:d error:&e];if(!pipeline){NSLog(@"%@",e);exit(2);}return pipeline;
 };
 linePipe=make(@"wireVertex",@"wireInk",true);
 skyPipe=make(@"skyVertex",@"sky",false);modelPipe=make(@"geometry",@"material",false);firePipe=make(@"jetVertex",@"jetFragment",true);
 dustPipe=make(@"sparkVertex",@"sparkFragment",true);
 warpPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"warpVertices"] error:&error];
 auto initNoise=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"generateFlow"] error:&error];
 if(!warpPipe||!initNoise){NSLog(@"%@",error);exit(2);}
 auto flow=[MTLTextureDescriptor new];flow.textureType=MTLTextureType3D;
 flow.pixelFormat=MTLPixelFormatRGBA8Unorm;flow.width=flow.height=flow.depth=128;
 flow.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;flow.storageMode=MTLStorageModePrivate;
 eddy=[device newTextureWithDescriptor:flow];
 auto init=[queueGPU commandBuffer];auto grid=[init computeCommandEncoder];
 [grid setComputePipelineState:initNoise];[grid setTexture:eddy atIndex:0];
 [grid dispatchThreads:MTLSizeMake(128,128,128) threadsPerThreadgroup:MTLSizeMake(8,4,4)];[grid endEncoding];
 [init commit];[init waitUntilCompleted];if(init.error){NSLog(@"%@",init.error);exit(2);}
 MTLDepthStencilDescriptor* d=[MTLDepthStencilDescriptor new];d.depthCompareFunction=MTLCompareFunctionGreater;d.depthWriteEnabled=YES;depthState=[device newDepthStencilStateWithDescriptor:d];
 sumPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"integrate"] error:&error];
 compPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"composite"] error:&error];if(!sumPipe||!compPipe){NSLog(@"%@",error);exit(2);}
 auto tex=[](MTLPixelFormat f,MTLTextureUsage u,bool shared=false,bool levels=false){
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:W height:H mipmapped:levels];desc.storageMode=shared?MTLStorageModeShared:MTLStorageModePrivate;desc.usage=u;return [device newTextureWithDescriptor:desc];};
 detailA=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 engraving=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 detailB=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 sceneTex=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 auto msaa=[](MTLPixelFormat fmt){
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:W height:H mipmapped:NO];
  if(!live){desc.textureType=MTLTextureType2DMultisample;desc.sampleCount=4;}desc.storageMode=MTLStorageModeMemoryless;desc.usage=MTLTextureUsageRenderTarget;
  return [device newTextureWithDescriptor:desc];
 };
 if(!live){
  partialColor=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
  for(auto &a:partialGuide)a=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 }
 history.prepare(device,W,H);
 tempered=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite);
 negative=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite);
 lightPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"prepareSharp"] error:&error];
 shutterPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"motionShutter"] error:&error];
 surfacePipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"surfaceLight"] error:&error];
 if(!surfacePipe||!tempered||!negative||!lightPipe||!shutterPipe){NSLog(@"%@",error);exit(2);}
 guidePipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"buildGuides"] error:&error];
 if(!guidePipe){NSLog(@"%@",error);exit(2);}
 for(int i=0;i<3;i++){
  guides[i]=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget);
  attributes[i]=msaa(MTLPixelFormatRGBA16Float);
 }
 msaaTex=msaa(MTLPixelFormatRGBA16Float);
 depthTex=msaa(MTLPixelFormatDepth32Float);
 accumTex=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite,false,true);
 overlay=tex(MTLPixelFormatRGBA8Unorm,MTLTextureUsageShaderRead,true);
 output=[device newBufferWithLength:W*H*bytesPerPixel options:MTLResourceStorageModeShared];
 spare=[device newBufferWithLength:W*H*bytesPerPixel options:MTLResourceStorageModeShared];
 writer=dispatch_queue_create("fleet.write",DISPATCH_QUEUE_SERIAL);
 if(!writer||!output||!spare)abort();
}
Model& getModel(const string& key){
 if(!models.count(key)){
  NSData* data=[NSData dataWithContentsOfFile:[cache stringByAppendingPathComponent:[NSString stringWithFormat:@"%s.bin",key.c_str()]] options:NSDataReadingMappedIfSafe error:nil];
  auto ptr=(const uint32_t*)data.bytes;
  if(!ptr||data.length!=8+48*ptr[0]+4*ptr[1])abort();
  models[key]={[device newBufferWithBytes:ptr+2 length:48*ptr[0] options:MTLResourceStorageModeShared],[device newBufferWithBytes:ptr+2+12*ptr[0] length:4*ptr[1] options:MTLResourceStorageModeShared],ptr[1],nil,0,0};
  auto &m=models[key];
  NSString *sub=[cache stringByAppendingPathComponent:[NSString stringWithFormat:@"%s.parts",key.c_str()]];
  if([[NSFileManager defaultManager] fileExistsAtPath:sub]){
   NSData *aux=[NSData dataWithContentsOfFile:sub options:NSDataReadingMappedIfSafe error:nil];
   m.offset=ptr[0]*16;m.lines=(aux.length-m.offset)/4;
   if(aux.length<m.offset||m.lines%2)abort();
   m.parts=[device newBufferWithBytes:aux.bytes length:aux.length options:MTLResourceStorageModeShared];
  }
 }
 return models.at(key);
}
#include "acceleration.h"
void encodeFrame(int frame){
 auto begin=std::chrono::steady_clock::now();
 id<MTLCommandBuffer> cmd=[queueGPU commandBuffer];
 // The GPU watchdog applies to a submission. A bank of 33 overlapping
 // translucent volumes can be much more expensive than the average shot.
 // Keep HDR and centre guides in private native textures across partitions.
 double frameMs=0, peakMs=0;
 unsigned submitted=0;
 auto complete=[&](int view){
  [cmd commit];[cmd waitUntilCompleted];
  if(cmd.status!=MTLCommandBufferStatusCompleted || cmd.error){
   fprintf(stderr,"GPU submission failed at frame %d view %d: %s\n",frame,view,
           cmd.error.localizedDescription.UTF8String ?: "command failed");
   fflush(nullptr);std::_Exit(4);
  }
  const double duration=1000.*(cmd.GPUEndTime-cmd.GPUStartTime);
  frameMs+=duration;peakMs=max(peakMs,duration);submitted++;
 };
 Shot center(frame,0);
 bool reset=history.discontinuity(frame,center.cut.start);
 Shot prev(reset?frame:frame-1,0);
 if(prev.objects.size()!=center.objects.size())reset=true;
 if(!reset)for(size_t i=0;i<center.objects.size();i++)
  if(prev.objects[i].key!=center.objects[i].key)reset=true;
 if(reset){prev=center;resets++;}
 simd_float2 shift={0,0};
 if(!reset){
  auto halton=[](int n,int b){float p=0,d=1;while(n){d/=b;p+=(n%b)*d;n/=b;}return p;};
  shift={halton(frame%32+1,2)-.5f,halton(frame%32+1,3)-.5f};
 }
 static vector<unsigned char> gfx(W*H*4);
 draw(gfx.data(),center);
 [overlay replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:gfx.data() bytesPerRow:4*W];
 for(int view=-3;view<shutterSamples;view++){
  if(view==-3&&center.l.punch.z==0)continue;
  if((view==-2&&center.l.boxB.z<=0)||(view==-1&&center.l.boxA.z<=0))continue;
  unsigned j=max(0,view);
  Shot shot(frame,view<0?0:((j+.5f)/shutterSamples-.5f)*shutter,max(0,-view));
  Lens& l=shot.l;
  if(!shot.jets.empty())l.info.x=shot.jetClock();
  if(view>=0){l.misc.z=2*shift.x/W;l.misc.w=-2*shift.y/H;}
  const bool record=view==shutterSamples/2;
  auto meshes=[&](id<MTLRenderCommandEncoder> enc,bool wire=false){
   for(auto &o:shot.objects){
    auto &model=getModel(o.key);
    if(wire&&!model.lines)continue;
    if(o.spread.x>0&&!model.parts)abort();
    [enc setVertexBuffer:model.parts?model.parts:model.vertices offset:0 atIndex:3];
    [enc setVertexBytes:&o.spread length:sizeof(F)*2 atIndex:4];
    [enc setVertexBuffer:model.vertices offset:0 atIndex:0];
    if(!wire){
     size_t idx=&o-shot.objects.data();
     bool same=record&&idx<prev.objects.size()&&prev.objects[idx].key==o.key;
     auto& old=same?prev.objects[idx]:o;
     [enc setVertexBytes:&prev.l length:sizeof(Lens) atIndex:5];
     [enc setVertexBuffer:[device newBufferWithBytes:old.poses length:sizeof old.poses options:MTLResourceStorageModeShared] offset:0 atIndex:6];
     [enc setVertexBytes:&old.spread length:sizeof(F)*2 atIndex:7];
    }
    [enc setVertexBuffer:[device newBufferWithBytes:o.poses length:sizeof o.poses options:MTLResourceStorageModeShared] offset:0 atIndex:2];
    if(wire)[enc drawIndexedPrimitives:MTLPrimitiveTypeLine indexCount:model.lines indexType:MTLIndexTypeUInt32 indexBuffer:model.parts indexBufferOffset:model.offset];
    else [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:model.count indexType:MTLIndexTypeUInt32 indexBuffer:model.indices indexBufferOffset:0];
   }
  };
  TraceScene rt;
  rt.prepare(cmd,shot);
  l.trace={float(view<0?8:frame%16),float(shot.jets.size()),view<0?1.f:-1.f,record?1.f:0.f};
  // Avoid one monolithic encoder on a close pass through the plumes.
  // The viewport, sample origins and projections are common to every
  // stripe. Only the final resolved pixels under each scissor are copied.
  // No tile-local postprocessing. Depth, glow, blur, history and text
  // operate on the assembled, native-sized frame.
  int regions=1;
  if(!live&&!singleRegion){
   if(shot.jets.size()>=32)regions=(shot.cut.beat==174&&shot.u<.45)?4:2;
   else if(shot.jets.size()>=20)regions=3;
   else if(shot.cut.beat==206)regions=3;
   else if(shot.cut.beat==238)regions=2;
  }
  bool tiles=regions>1;
  for(int region=0;region<regions;region++)@autoreleasepool{
  NSUInteger x0=W*region/regions,dx=W*(region+1)/regions-x0;
  auto rp=[MTLRenderPassDescriptor renderPassDescriptor];auto c=rp.colorAttachments[0];
  id<MTLTexture> capture=view==-3?engraving:view==-2?detailB:view==-1?detailA:sceneTex;
  c.texture=live?capture:msaaTex;if(!live)c.resolveTexture=tiles?partialColor:capture;
  c.loadAction=MTLLoadActionDontCare;c.storeAction=live?MTLStoreActionStore:MTLStoreActionMultisampleResolve;
  for(int i=0;i<3;i++){
   auto g=rp.colorAttachments[i+1];g.texture=attributes[i];
   g.loadAction=record?MTLLoadActionClear:MTLLoadActionDontCare;
   g.clearColor=MTLClearColorMake(0,0,0,0);
   g.storeAction=record?MTLStoreActionMultisampleResolve:MTLStoreActionDontCare;
   if(record){
    if(!live)g.resolveTexture=tiles?partialGuide[i]:guides[i];
    else{g.texture=guides[i];g.storeAction=MTLStoreActionStore;}
   }
  }
  rp.depthAttachment.texture=depthTex;rp.depthAttachment.loadAction=MTLLoadActionClear;rp.depthAttachment.clearDepth=0;rp.depthAttachment.storeAction=MTLStoreActionDontCare;
  auto enc=[cmd renderCommandEncoderWithDescriptor:rp];
  if(tiles)[enc setScissorRect:MTLScissorRect{x0,0,dx,NSUInteger(H)}];
  [enc setVertexBytes:&l length:sizeof l atIndex:1];[enc setFragmentBytes:&l length:sizeof l atIndex:1];
  [enc setRenderPipelineState:skyPipe];[enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
  [enc setRenderPipelineState:modelPipe];[enc setDepthStencilState:depthState];
  rt.bind(enc);
  Jet placeholder={};
  [enc setFragmentBytes:shot.jets.empty()?&placeholder:shot.jets.data() length:max(sizeof(Jet),shot.jets.size()*sizeof(Jet)) atIndex:4];
  [enc setFragmentTexture:eddy atIndex:0];meshes(enc);
  if(l.ink.x>.0001){
   [enc setDepthStencilState:nil];[enc setRenderPipelineState:linePipe];meshes(enc,true);
  }
  if(!shot.jets.empty()){
   [enc setRenderPipelineState:firePipe];[enc setDepthStencilState:nil];
   [enc setVertexBytes:shot.jets.data() length:shot.jets.size()*sizeof(Jet) atIndex:0];
   [enc setCullMode:MTLCullModeFront];
   [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:12*12 instanceCount:shot.jets.size()];
   [enc setCullMode:MTLCullModeNone];[enc setRenderPipelineState:dustPipe];
   [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:shot.jets.size()*768];
  }
  [enc endEncoding];
  if(tiles){
   auto stitch=[cmd blitCommandEncoder];
   auto copy=[&](id<MTLTexture> source,id<MTLTexture> target){
    auto corner=MTLOriginMake(x0,0,0);
    [stitch copyFromTexture:source sourceSlice:0 sourceLevel:0 sourceOrigin:corner
        sourceSize:MTLSizeMake(dx,H,1) toTexture:target destinationSlice:0 destinationLevel:0 destinationOrigin:corner];
   };
   copy(partialColor,capture);
   if(record)for(int a=0;a<3;a++)copy(partialGuide[a],guides[a]);
   [stitch endEncoding];
   if(region+1<regions){complete(view);cmd=[queueGPU commandBuffer];}
  }
  }
  if(view<0){
   if(!live){complete(view);cmd=[queueGPU commandBuffer];}
   continue;
  }
  auto k=[cmd computeCommandEncoder];[k setComputePipelineState:sumPipe];[k setTexture:sceneTex atIndex:0];[k setTexture:accumTex atIndex:1];[k setTexture:engraving atIndex:2];[k setBytes:&l length:sizeof l atIndex:0];[k setBytes:&j length:4 atIndex:1];
  [k dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[k endEncoding];
 }
 if(!center.jets.empty()){
  auto filter=[cmd blitCommandEncoder];[filter generateMipmapsForTexture:accumTex];[filter endEncoding];
 }
 // Use a scratch target until the shutter stage reuses this storage.
 auto pre=[cmd computeCommandEncoder];[pre setComputePipelineState:surfacePipe];
 [pre setTexture:accumTex atIndex:0];[pre setTexture:negative atIndex:1];
 for(int j=0;j<3;j++)[pre setTexture:guides[j] atIndex:j+2];
 [pre dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[pre endEncoding];
 auto gl=[cmd computeCommandEncoder];[gl setComputePipelineState:guidePipe];
 [gl setTexture:negative atIndex:0];for(int i=0;i<3;i++)[gl setTexture:guides[i] atIndex:i+1];
 Lens& current=center.l;
 bool hot=!center.jets.empty()||current.info.z==4;
 F config={1.f/shutterSamples,.005f*current.eye.w,reset?1.f:0.f,hot?.20f:0.f};
 history.bindOutputs(gl,4);[gl setBytes:&config length:sizeof config atIndex:0];
 [gl dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[gl endEncoding];
 P x=current.ax.xyz,y=current.ay.xyz,z=current.az.xyz,e=current.eye.xyz;
 M V=simd_matrix(F{x.x,y.x,z.x,0},F{x.y,y.y,z.y,0},F{x.z,y.z,z.z,0},
                 F{-simd_dot(x,e),-simd_dot(y,e),-simd_dot(z,e),1});
 float scale=2*current.ax.w;
 M projection=simd_matrix(F{scale*.5625f,0,0,0},F{0,scale,0,0},F{current.ay.w,current.az.w,0,1},F{0,0,config.y,0});
 auto filtered=history.encode(cmd,frame,center.cut.start,V,projection,shift,reset);
 current.trace={config.x,float(center.jets.size()),live?1.f:0.f,reset?1.f:0.f};
 // One history update per output frame. The shutter never feeds back into it.
 auto dispatch=[&](id<MTLComputeCommandEncoder> e){
  [e dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[e endEncoding];
 };
 auto lighting=[cmd computeCommandEncoder];[lighting setComputePipelineState:lightPipe];
 [lighting setTexture:filtered atIndex:4];[lighting setTexture:history.fx.reactiveMaskTexture atIndex:5];
 [lighting setTexture:negative atIndex:0];[lighting setTexture:tempered atIndex:1];
 [lighting setBytes:&current length:sizeof current atIndex:1];dispatch(lighting);
 F motion={shift.x,shift.y,shutter,reset?1.f:0.f};
 auto blur=[cmd computeCommandEncoder];[blur setComputePipelineState:shutterPipe];
 [blur setTexture:tempered atIndex:0];[blur setTexture:history.fx.motionTexture atIndex:1];
 [blur setTexture:history.fx.depthTexture atIndex:2];[blur setTexture:negative atIndex:3];
 [blur setBytes:&motion length:sizeof motion atIndex:0];dispatch(blur);
 auto k=[cmd computeCommandEncoder];[k setComputePipelineState:compPipe];
 [k setTexture:negative atIndex:4];
 [k setTexture:accumTex atIndex:0];[k setTexture:overlay atIndex:1];[k setTexture:detailA atIndex:2];[k setTexture:detailB atIndex:3];
 [k setBuffer:output offset:0 atIndex:0];[k setBytes:&center.l length:sizeof(Lens) atIndex:1];
 [k dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[k endEncoding];
 complete(shutterSamples-1);
 if(submitted<unsigned(shutterSamples))abort();
 totalGPU+=frameMs/1000.;peakPassMs=max(peakPassMs,peakMs);submissions+=submitted;
 if(timingLog){
  auto elapsed=std::chrono::duration<double>(std::chrono::steady_clock::now()-begin).count();
  fprintf(timingLog,"%d,%d,%d,%.6f,%.6f,%u,%.6f\n",frame,center.cut.start,reset,frameMs,1000.*elapsed,submitted,peakMs);
  if(!live)fflush(timingLog);
 }
 // Bounded double buffer. Back pressure waits for the preceding write
 // before its memory can become a GPU target again. No frames dropped.
 dispatch_sync(writer,^{});
 id<MTLBuffer> ready=output;
 output=spare;spare=ready;
 size_t bytes=W*H*bytesPerPixel;
 dispatch_async(writer,^{
  if(fwrite(ready.contents,1,bytes,stdout)!=bytes)std::_Exit(3);
 });
}
void timelineCheck(){
 // All artist-specified approach lengths use the same half-action point
 // in seconds at either rate. Exercise the actual animation function.
 auto testApproach=[](int landing,int length){
  int a=landing-int(length*cadence),b=(a+landing)/2;
  if(std::abs((landing-a)/float(fps)-length/designRate)>.00001f)abort();
  Shot start(a,0),middle(b,0),end(landing,0);
  if(start.cut.start!=end.cut.start||middle.cut.start!=end.cut.start)abort();
  if(start.arrive(landing,length)>.00001f||std::abs(middle.arrive(landing,length)-.5f)>.0001f||
     end.arrive(landing,length)<.99999f)abort();
 };
 testApproach(beatF.at(175),16);
 testApproach(beatF.at(79),11);
 testApproach(mark(7,2),10);
 int views[4]={};
 int checkedSamples=0;
 int last=0;
 for(auto& c:cuts){
  if(c.start!=last||c.end<=last||(c.beat>=0&&c.start!=beatF.at(c.beat)))abort();
  last=c.end;
 }
 if(last!=totalFrames)abort();
 for(int i=0;i<last;i++)@autoreleasepool{
  Shot main(i,0);
  if(!(main.travel>=0.f&&main.travel<=1.f))abort();
  if(i>main.cut.start&&main.travel<=Shot(i-1,0).travel)abort();
  auto validate=[&](Shot& s,int view){
   const auto& l=s.l;
   if(s.objects.empty()||l.eye.w<.01||l.ax.w<=.1||s.jets.size()*sizeof(Jet)>4096)abort();
   for(auto v:{l.eye,l.ax,l.ay,l.az,l.info,l.fx,l.misc,l.design,l.ink,l.stage,l.boxA,l.boxB,l.punch}){
    for(int j=0;j<4;j++)if(!std::isfinite(v[j]))abort();
   }
   for(auto& o:s.objects){
    auto& model=getModel(o.key);
    if(o.spread.x>0&&!model.parts)abort();
    if(!model.count||model.count%3||o.spread.x>1.01||o.spread.x<-.001)abort();
   }
   views[view]++;
  };
  validate(main,0);
  // Validate the centre geometry used by the motion shutter. Includes
  // the subframe immediately before each new shot's nominal time.
  for(int j=0;j<temporal;j++){
   Shot sample(i,((j+.5f)/temporal-.5f)*shutter);
   if(sample.cut.start!=main.cut.start||sample.objects.empty()||sample.jets.size()*sizeof(Jet)>4096)abort();
   const Lens& l=sample.l;
   if(l.eye.w<.01||l.ax.w<.1||!std::isfinite(sample.jetClock()))abort();
   for(auto v:{l.eye,l.ax,l.ay,l.az,l.info,l.fx,l.misc,l.ink,l.stage,l.punch}){
    for(int k=0;k<4;k++)if(!std::isfinite(v[k]))abort();
   }
   for(const Jet& flame:sample.jets){
    if(!(flame.base.w>0.&&simd_length(flame.tip.xyz-flame.base.xyz)>0.))abort();
    for(auto v:{flame.base,flame.tip,flame.a})for(int k=0;k<4;k++)if(!std::isfinite(v[k]))abort();
   }
   checkedSamples++;
  }
  // Check the full span of every inset, including the two full-height panels.
  for(auto box:{main.l.boxA,main.l.boxB}){
   if(box.z<1)continue;
   bool split=main.cut.beat==88||main.cut.beat==137;
   float labelBottom=split?railTop-22:box.y+box.w;
   if(labelBottom>railTop-14){
    fprintf(stderr,"Inset overlaps chapter rail, frame %d\n",i);abort();
   }
  }
  for(int view=1;view<=3;view++){
   if(view==1&&main.l.boxA.z<=0)continue;
   if(view==2&&main.l.boxB.z<=0)continue;
   if(view==3&&main.l.punch.z<=0)continue;
   Shot other(i,0,view);validate(other,view);
  }
 }
 if(checkedSamples!=totalFrames*temporal)abort();
 printf("Camera/jet shutter samples: %d\n",checkedSamples);
 printf("Frames: primary=%d, insert1=%d, insert2=%d, background=%d\n",views[0],views[1],views[2],views[3]);
}

int main(int argc,const char** argv){
 @autoreleasepool{
  if(argc<5)return 1;
  cache=[NSString stringWithUTF8String:argv[1]];loadData([NSString stringWithUTF8String:argv[2]]);
  live=getenv("FLEET_INTERACTIVE")!=nullptr;shutterSamples=live?1:temporal;
  bool full=!strcmp(argv[4],"full");
  const char *study=getenv("FLEET_STUDY");
  isolated=getenv("FLEET_LIGHTING_CONTROL")!=nullptr;
  singleRegion=getenv("FLEET_ONE_REGION")!=nullptr;
  if(full&&(live||study||isolated||singleRegion))abort();
  if(live){
   pixelScale=getenv("FLEET_NATIVE_MONITOR")?3:1;bytesPerPixel=4;
   W=artW*pixelScale;H=artH*pixelScale;
  }else if(study){
   shutterSamples=atoi(study);
   if(shutterSamples!=1)abort();
  }
  if(full&&(W!=3840||H!=2160||bytesPerPixel!=8||shutterSamples!=temporal))abort();
  setup([NSString stringWithUTF8String:argv[3]]);
  if(!strcmp(argv[4],"timeline")){timelineCheck();history.fx=nil;return 0;}
  vector<int> frames;
  if(!strcmp(argv[4],"full"))for(int i=0;i<totalFrames;i++)frames.push_back(i);
  else for(int j=4;j<argc;j++){auto i=atoi(argv[j]);if(i<0||i>=totalFrames)abort();frames.push_back(i);}
  if(const char *file=getenv("FLEET_TIMINGS")){
   timingLog=fopen(file,"wx");if(!timingLog)return 5;
   fprintf(timingLog,"frame,cut,reset,gpu_ms,wall_ms,submissions,peak_pass_ms\n");
  }
  auto start=std::chrono::steady_clock::now();
  int n=0;
  for(int i:frames)@autoreleasepool{
   encodeFrame(i);n++;
   if(n==frames.size()){dispatch_sync(writer,^{});if(fflush(stdout))return 3;}
   if(n%30==0||n==frames.size()){
    double seconds=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    fprintf(stderr,"%d/%zu frames  %.2fs  %.2f fps\n",n,frames.size(),seconds,n/seconds);
   }
  }
  fprintf(stderr,"MetalFX native %d x %d, %d frames / %u resets / %.3f GPU ms / %d exposures\n",W,H,n,resets,totalGPU*1000,shutterSamples);
  fprintf(stderr,"Metal RT %s, %llu views, %llu rigid groups, %llu flex groups, %llu refits\n",device.name.UTF8String,trees,fixedBuilds,flexBuilds,refits);
  fprintf(stderr,"Submission count %llu, peak %.3f GPU ms\n",(unsigned long long)submissions,peakPassMs);
  if(timingLog)fclose(timingLog);
  history.fx=nil;
 }
 return 0;
}
