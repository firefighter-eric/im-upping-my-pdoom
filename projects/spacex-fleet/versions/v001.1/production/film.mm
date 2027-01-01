#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#import <simd/simd.h>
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
constexpr int W=1280,H=720;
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
struct Lens{F eye,ax,ay,az,info,fx,misc,design;};
struct Jet{F base,tip,a;};
struct Object{string key;M poses[96];};
struct Cut{int beat,start,end;string tag;};
struct Label{string name,sub,stat,caption;int pos=0;};
vector<Cut> cuts;
std::map<int,int> beatF,frameBeat;
std::map<string,vector<P>> hubs;
std::map<string,vector<float>> energy;
void loadData(NSString* base){
 auto json=[&](NSString* n)->NSDictionary*{return [NSJSONSerialization JSONObjectWithData:[NSData dataWithContentsOfFile:[base stringByAppendingPathComponent:n]] options:0 error:nil];};
 NSDictionary* music=json(@"score.json");
 for(NSDictionary* row in music[@"events"])cuts.push_back({[row[@"beat"] intValue],[row[@"frame"] intValue],[row[@"end_frame"] intValue],[row[@"scene"] UTF8String]});
 for(NSDictionary* row in music[@"beats"])beatF[[row[@"id"] intValue]]=[row[@"frame"] intValue];
 for(auto [id,frame]:beatF)frameBeat[frame]=id;
 for(NSArray* row in music[@"envelope"]){energy["bass"].push_back([row[0] floatValue]);energy["attack"].push_back([row[1] floatValue]);}
 NSDictionary* layouts=json(@"engine-layouts.json")[@"positions"];
 for(NSString* key in layouts)for(NSArray* row in layouts[key])hubs[[key UTF8String]].push_back(P{[row[0] floatValue],0,[row[1] floatValue]});
 if(cuts.empty()||cuts.back().end!=3840||energy["bass"].size()!=3840||hubs["super-heavy-b23"].size()!=33)abort();
}
struct Shot{
 Lens l={};vector<Object> objects;vector<Jet> jets;Label label;
 int frame;Cut cut;float t,u,phase,beat,hit,power,accent,speed,roll,progress;
 Shot(int i,float dt){
  frame=i;t=(i+dt)/30.f;
  for(auto& c:cuts)if(c.start<=i&&i<c.end)cut=c;
  u=sat((i+dt-cut.start)/(cut.end-cut.start));
  auto it=frameBeat.upper_bound(i);
  int now=it==frameBeat.begin()?-5:std::prev(it)->first,next=it==frameBeat.end()?3848:it->first;
  phase=sat((i+dt-now)/(next-now));beat=(it==frameBeat.begin()?-1:std::prev(it)->second)+phase;
  power=energy["bass"][i];accent=energy["attack"][i];hit=expf(-phase*8)*(.38+.62*power);
  speed=.18*u+.44*ramp(-.16,.25,u)+.38*ramp(.75,1.16,u);
  progress=.34*u+.66*ramp(.19,.77,u);
  roll=0;
  l.info={t,.16f*t+.68f*speed,0,0};l.fx={2,0,hit,1};l.misc={2.6f,0,0,0};
  objects.reserve(10);
  scene();
  int id=cut.beat;
  // A whip starts only in the last fractions of a beat. The lettering stays locked.
  bool macro=id==1||id==4||id==20||id==46||id==68||id==92||id==106||id==114||id==124||id==142||id==146||id==156||id==227;
  bool sweep=id==14||id==24||id==38||id==62||id==110||id==126||id==150;
  bool action=id==28||id==73||id==78||id==137||id==174||id==178||id==182||id==186||id==210||id==218;
  float pre=ramp(cut.end-9,cut.end+3,i+dt);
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
 void jetsAt(M m,string type,float len,float gain=1,float blue=0,float radius=.5){
  vector<P> single{P{0,0,0}},triple{P{0,0,.926},P{.802,0,-.463},P{-.802,0,-.463}};
  if(type=="ship"||type=="six")triple={P{0,.072,1.089},P{.943,.072,-.5445},P{-.943,.072,-.5445}};
  if(type=="six"){
   triple.push_back(P{2.583,.026,1.492});triple.push_back(P{0,.026,-2.983});triple.push_back(P{-2.583,.026,1.492});
  }
  const auto& ps=type=="single"?single:(type=="triple"||type=="ship"||type=="six")?triple:hubs.at(type);
  if(len<.02||gain<.001)return;
  int i=0;
  for(auto pos:ps){
   float seed=i++*2.341f;
   bool cluster=ps.size()>=6;
   float clock=cut.beat==73?38.78+.27*(t-38.78)+.41*ramp(.73,1,u):t;
   float v=len*(.91+.08*sin(clock*37+seed)+.075*sin(clock*22+seed*3.7)+.1*power);
   float r=radius*(type=="six"&&i>3?1.87f:1.f);
   if(cluster)v*=.40+.23*sin(seed*1.71+clock*4.1)+.08*hit;
   v=max(.25f,v);
   P start=pos+P{0,.04,0};
   if(type=="super-heavy-b23"&&i<=30)start.y+=.224;
   P a=point(m,start),b=point(m,pos+P{v*.025*sin(seed+clock*28),-v,v*.024*cos(seed*1.2+clock*25)});
   jets.push_back({simd_make_float4(a,r*1.93f),simd_make_float4(b,r*2.4f+v*(cluster?.35f:.25f)),{gain*(cluster?.69f:1.f),blue,seed,0}});
  }
  // After the shock cells, neighbouring jets merge into a turbulent column.
  if(ps.size()>=6){
   bool fh=type=="falcon-heavy",big=type=="super-heavy-b23";
   float r=big?4.72:type=="six"?3.24:1.95;
   for(int j=fh?-1:0;j<=(fh?1:0);j++){
    P a=point(m,P{4.25*j,-len*.034,0}),b=point(m,P{4.25*j+.015*len*sin(t*14),-len*(1+.06*sin(t*19+j)+.07*hit),0});
    jets.push_back({simd_make_float4(a,r*2.2f),simd_make_float4(b,r*2.5f+len*.27f),{gain*(big?1.4f:1.12f),blue,2.63f*j+13.41f,1}});
   }
  }
  l.info.w=max(l.info.w,gain);
 }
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
#include "graphics.h"
struct Model{id<MTLBuffer> vertices,indices;unsigned count;};
id<MTLDevice> device;
id<MTLCommandQueue> queueGPU;
id<MTLRenderPipelineState> skyPipe,modelPipe,firePipe,shadowPipe;
id<MTLDepthStencilState> depthState,jetDepth;
id<MTLComputePipelineState> sumPipe,compPipe;
id<MTLTexture> sceneTex,msaaTex,depthTex,accumTex,overlay,shadowTex;
id<MTLBuffer> output;
std::map<string,Model> models;
NSString* cache;
void setup(NSString* shader){
 device=MTLCreateSystemDefaultDevice();queueGPU=[device newCommandQueue];
 NSError* error=nil;
 id<MTLLibrary> lib=[device newLibraryWithSource:[NSString stringWithContentsOfFile:shader encoding:NSUTF8StringEncoding error:nil] options:nil error:&error];
 if(!lib){NSLog(@"%@",error);exit(2);}
 auto make=[&](NSString* v,NSString* f,bool additive){
  MTLRenderPipelineDescriptor* d=[MTLRenderPipelineDescriptor new];
  d.vertexFunction=[lib newFunctionWithName:v];if(f)d.fragmentFunction=[lib newFunctionWithName:f];
  d.rasterSampleCount=f?4:1;
  auto a=d.colorAttachments[0];a.pixelFormat=f?MTLPixelFormatRGBA16Float:MTLPixelFormatInvalid;
  if(additive){a.blendingEnabled=YES;a.sourceRGBBlendFactor=MTLBlendFactorOne;a.destinationRGBBlendFactor=MTLBlendFactorOne;a.writeMask=MTLColorWriteMaskRed|MTLColorWriteMaskGreen|MTLColorWriteMaskBlue;}
  d.depthAttachmentPixelFormat=MTLPixelFormatDepth32Float;
  NSError* e=nil;id<MTLRenderPipelineState> pipeline=[device newRenderPipelineStateWithDescriptor:d error:&e];if(!pipeline){NSLog(@"%@",e);exit(2);}return pipeline;
 };
 shadowPipe=make(@"shadowVertex",nil,false);skyPipe=make(@"skyVertex",@"sky",false);modelPipe=make(@"geometry",@"material",false);firePipe=make(@"jetVertex",@"jetFragment",true);
 MTLDepthStencilDescriptor* d=[MTLDepthStencilDescriptor new];d.depthCompareFunction=MTLCompareFunctionGreater;d.depthWriteEnabled=YES;depthState=[device newDepthStencilStateWithDescriptor:d];d.depthWriteEnabled=NO;jetDepth=[device newDepthStencilStateWithDescriptor:d];
 sumPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"integrate"] error:&error];
 compPipe=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"composite"] error:&error];if(!sumPipe||!compPipe){NSLog(@"%@",error);exit(2);}
 auto tex=[](MTLPixelFormat f,MTLTextureUsage u,bool shared=false){
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:f width:W height:H mipmapped:NO];desc.storageMode=shared?MTLStorageModeShared:MTLStorageModePrivate;desc.usage=u;return [device newTextureWithDescriptor:desc];};
 sceneTex=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead);
 auto msaa=[](MTLPixelFormat fmt){
  auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:W height:H mipmapped:NO];
  desc.textureType=MTLTextureType2DMultisample;desc.sampleCount=4;desc.storageMode=MTLStorageModeMemoryless;desc.usage=MTLTextureUsageRenderTarget;
  return [device newTextureWithDescriptor:desc];
 };
 msaaTex=msaa(MTLPixelFormatRGBA16Float);
 depthTex=msaa(MTLPixelFormatDepth32Float);
 auto sh=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatDepth32Float width:2048 height:2048 mipmapped:NO];
 sh.storageMode=MTLStorageModePrivate;sh.usage=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead;
 shadowTex=[device newTextureWithDescriptor:sh];
 accumTex=tex(MTLPixelFormatRGBA16Float,MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite);
 overlay=tex(MTLPixelFormatRGBA8Unorm,MTLTextureUsageShaderRead,true);
 output=[device newBufferWithLength:W*H*4 options:MTLResourceStorageModeShared];
}
Model& getModel(const string& key){
 if(!models.count(key)){
  NSData* data=[NSData dataWithContentsOfFile:[cache stringByAppendingPathComponent:[NSString stringWithFormat:@"%s.bin",key.c_str()]] options:NSDataReadingMappedIfSafe error:nil];
  auto ptr=(const uint32_t*)data.bytes;
  if(!ptr||data.length!=8+48*ptr[0]+4*ptr[1])abort();
  models[key]={[device newBufferWithBytes:ptr+2 length:48*ptr[0] options:MTLResourceStorageModeShared],[device newBufferWithBytes:ptr+2+12*ptr[0] length:4*ptr[1] options:MTLResourceStorageModeShared],ptr[1]};
 }
 return models.at(key);
}
void encodeFrame(int frame){
 auto cmd=[queueGPU commandBuffer];
 Shot center(frame,0);
 static vector<unsigned char> gfx(W*H*4);
 draw(gfx.data(),center);
 [overlay replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:gfx.data() bytesPerRow:4*W];
 const float jit[4][2]={{-.375,-.125},{.125,-.375},{-.125,.375},{.375,.125}};
 for(unsigned j=0;j<4;j++){
  Shot shot(frame,((j+.5)/4.-.5)*.55);
  Lens& l=shot.l;l.misc.z=jit[j][0]*2/W;l.misc.w=jit[j][1]*2/H;
  auto meshes=[&](id<MTLRenderCommandEncoder> enc){
   for(auto &o:shot.objects){
    auto &model=getModel(o.key);
    [enc setVertexBuffer:model.vertices offset:0 atIndex:0];
    [enc setVertexBuffer:[device newBufferWithBytes:o.poses length:sizeof o.poses options:MTLResourceStorageModeShared] offset:0 atIndex:2];
    [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:model.count indexType:MTLIndexTypeUInt32 indexBuffer:model.indices indexBufferOffset:0];
   }
  };
  auto sr=[MTLRenderPassDescriptor renderPassDescriptor];
  sr.depthAttachment.texture=shadowTex;sr.depthAttachment.loadAction=MTLLoadActionClear;sr.depthAttachment.clearDepth=0;sr.depthAttachment.storeAction=MTLStoreActionStore;
  auto caster=[cmd renderCommandEncoderWithDescriptor:sr];
  [caster setRenderPipelineState:shadowPipe];[caster setDepthStencilState:depthState];
  [caster setVertexBytes:&l length:sizeof l atIndex:1];
  [caster setDepthBias:-.000001 slopeScale:-1.28 clamp:-.001];meshes(caster);[caster endEncoding];
  auto rp=[MTLRenderPassDescriptor renderPassDescriptor];auto c=rp.colorAttachments[0];
  c.texture=msaaTex;c.resolveTexture=sceneTex;c.loadAction=MTLLoadActionDontCare;c.storeAction=MTLStoreActionMultisampleResolve;
  rp.depthAttachment.texture=depthTex;rp.depthAttachment.loadAction=MTLLoadActionClear;rp.depthAttachment.clearDepth=0;rp.depthAttachment.storeAction=MTLStoreActionDontCare;
  auto enc=[cmd renderCommandEncoderWithDescriptor:rp];
  [enc setVertexBytes:&l length:sizeof l atIndex:1];[enc setFragmentBytes:&l length:sizeof l atIndex:1];
  [enc setRenderPipelineState:skyPipe];[enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:3];
  [enc setRenderPipelineState:modelPipe];[enc setDepthStencilState:depthState];
  [enc setFragmentTexture:shadowTex atIndex:0];meshes(enc);
  if(!shot.jets.empty()){
   [enc setRenderPipelineState:firePipe];[enc setDepthStencilState:jetDepth];
   [enc setVertexBytes:shot.jets.data() length:shot.jets.size()*sizeof(Jet) atIndex:0];
   [enc drawPrimitives:MTLPrimitiveTypeTriangle vertexStart:0 vertexCount:6 instanceCount:shot.jets.size()];
  }
  [enc endEncoding];
  auto k=[cmd computeCommandEncoder];[k setComputePipelineState:sumPipe];[k setTexture:sceneTex atIndex:0];[k setTexture:accumTex atIndex:1];[k setBytes:&l length:sizeof l atIndex:0];[k setBytes:&j length:4 atIndex:1];
  [k dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[k endEncoding];
 }
 auto k=[cmd computeCommandEncoder];[k setComputePipelineState:compPipe];[k setTexture:accumTex atIndex:0];[k setTexture:overlay atIndex:1];
 [k setBuffer:output offset:0 atIndex:0];[k setBytes:&center.l length:sizeof(Lens) atIndex:1];
 [k dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(16,16,1)];[k endEncoding];[cmd commit];[cmd waitUntilCompleted];
 if(cmd.error){NSLog(@"%@",cmd.error);exit(4);}
 if(fwrite(output.contents,1,W*H*4,stdout)!=W*H*4)exit(3);
}
int main(int argc,const char** argv){
 @autoreleasepool{
  if(argc<5)return 1;
  cache=[NSString stringWithUTF8String:argv[1]];loadData([NSString stringWithUTF8String:argv[2]]);
  setup([NSString stringWithUTF8String:argv[3]]);
  vector<int> frames;
  if(!strcmp(argv[4],"full"))for(int i=0;i<3840;i++)frames.push_back(i);
  else for(int j=4;j<argc;j++){auto i=atoi(argv[j]);if(i<0||i>=3840)abort();frames.push_back(i);}
  auto start=std::chrono::steady_clock::now();
  int n=0;
  for(int i:frames)@autoreleasepool{
   encodeFrame(i);n++;
   if(n%60==0||n==frames.size()){
    double seconds=std::chrono::duration<double>(std::chrono::steady_clock::now()-start).count();
    fprintf(stderr,"%d/%zu frames  %.2fs  %.2f fps\n",n,frames.size(),seconds,n/seconds);
   }
  }
 }
 return 0;
}
