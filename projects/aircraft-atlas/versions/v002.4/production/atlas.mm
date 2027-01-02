#import <Foundation/Foundation.h>
#import <CoreText/CoreText.h>
#import <CoreGraphics/CoreGraphics.h>
#include "MetalHistory.h"
#include "MetalExposure.h"
#include <vector>
#include <string>
#include <random>
#include <chrono>
#include <map>
using F=simd_float4;using P=simd_float3;using M=simd_float4x4;
using T=id<MTLTexture>;using B=id<MTLBuffer>;using A=id<MTLAccelerationStructure>;
using Cmd=id<MTLCommandBuffer>;using PS=id<MTLComputePipelineState>;
using std::vector;using std::string;
constexpr int W=3840,H=2160;
constexpr float radians=M_PI/180;
id<MTLDevice> device;
id<MTLCommandQueue> queue;
NSString *folder;
NSData *file(NSString *f){
 NSError *err=nil;
 auto d=[NSData dataWithContentsOfFile:[folder stringByAppendingPathComponent:f] options:NSDataReadingMappedIfSafe error:&err];
 if(!d){NSLog(@"Input %@: %@",f,err);exit(2);}return d;
}
void wait(Cmd cmd){[cmd commit];[cmd waitUntilCompleted];if(cmd.error){NSLog(@"GPU fault %@",cmd.error);exit(3);}}
T image(MTLPixelFormat format,int ms=1){
 auto d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:W height:H mipmapped:NO];
 if(ms>1){d.textureType=MTLTextureType2DMultisample;d.sampleCount=ms;}
 d.storageMode=ms>1?MTLStorageModeMemoryless:MTLStorageModePrivate;
 d.usage=ms>1?MTLTextureUsageRenderTarget:MTLTextureUsageShaderWrite|MTLTextureUsageShaderRead|MTLTextureUsageRenderTarget;
 auto t=[device newTextureWithDescriptor:d];if(!t)abort();return t;
}
B buf(const void* p,size_t bytes){
 auto b=[device newBufferWithBytes:p length:bytes options:MTLResourceStorageModeShared];if(!b)abort();return b;
}
B temp(size_t length){return [device newBufferWithLength:std::max(length,(size_t)16) options:MTLResourceStorageModePrivate];}
T noiseMap(){
 auto d=[MTLTextureDescriptor new];d.width=d.height=d.depth=128;d.textureType=MTLTextureType3D;d.pixelFormat=MTLPixelFormatR8Unorm;
 d.storageMode=MTLStorageModeShared;d.usage=MTLTextureUsageShaderRead;
 auto t=[device newTextureWithDescriptor:d];vector<uint8_t> n(128*128*128);
 std::mt19937 gen(147);for(auto& x:n)x=gen()>>24;
 [t replaceRegion:MTLRegionMake3D(0,0,0,128,128,128) mipmapLevel:0 slice:0 withBytes:n.data() bytesPerRow:128 bytesPerImage:128*128];return t;
}
#include "type.h"
struct Lens{M view,proj,stable,old;F eye,right,up,forward,sun,jit,timing,settings;};
F vec(P p,float w=0){return simd_make_float4(p,w);}
Lens camera(const F* src,int frame,NSDictionary *shot){
 Lens c={};
 auto config=src[1];float a=config.x*radians,b=config.y*radians,g=config.w*radians,zoom=config.z;
 P forward={-sinf(a)*cosf(b),-sinf(b),-cosf(a)*cosf(b)};
 P rt=simd_normalize(simd_cross(forward,P{0,1,0})),up=simd_cross(rt,forward);
 P right=rt*cosf(g)+up*sinf(g);up=simd_cross(right,forward);
 P eye=src[0].xyz-forward*(src[0].w*zoom);
 c.eye=vec(eye,1);c.right=vec(right);c.up=vec(up);c.forward=vec(forward);
 M view={vec(right,-simd_dot(right,eye)),vec(up,-simd_dot(up,eye)),vec(forward,-simd_dot(forward,eye)),F{0,0,0,1}};
 c.view=simd_transpose(view);
 c.proj=M{F{2*zoom,0,0,0},F{0,2*zoom*W/H,0,0},F{2*src[2].x,-2*src[2].y,0,1},F{0,0,.035,0}};
 c.stable=simd_mul(c.proj,c.view);
 auto halton=[](int n,int b){float p=0,d=1;while(n){d/=b;p+=(n%b)*d;n/=b;}return p;};
 c.jit={halton(frame%32+1,2)-.5f,halton(frame%32+1,3)-.5f,W,H};
 c.timing=src[3];float l=src[2].w;
 c.sun=vec(simd_normalize(P{-.49f*cosf(l)+.72f*sinf(l),.67f,.72f*cosf(l)+.49f*sinf(l)}));
 float entry=[shot[@"entry"] floatValue],exit=[shot[@"exit"] floatValue];
 float local=(frame-entry)/std::max(1.f,exit-entry);
 float progress=([shot[@"chapter"] intValue]+local)/std::max((NSUInteger)1,[shot[@"directory"] count]);
 c.settings={src[2].z,progress,[shot[@"side"] floatValue]?:1.f,([shot[@"high"] boolValue]?.13f:.83f)};
 if([shot[@"silent"] boolValue])c.settings.z=0;
 return c;
}
struct Record{uint64_t v,i;M normal;};
// Match glTF sidedness in the raster state. Avoiding a discard in the ray
// tracing shader lets the tile renderer cull hidden triangles early.
struct Span{unsigned first,count;bool twoSided;};
struct Rig{
 vector<Span> spans;
 B v,ib,links;unsigned bones,ic;vector<A> trees;vector<unsigned> offsets;
 Rig(NSString* key){
  auto pack=file([key stringByAppendingString:@".pack"]);
  auto u=(const uint32_t*)pack.bytes;
  auto data=file([NSString stringWithFormat:@"%d.vertices",u[0]]);
  if(!data.length||data.length%80)abort();
  v=buf(data.bytes,data.length);
  bones=u[1];ic=u[3];links=buf(u+4+2*bones,u[2]*4);ib=buf(u+4+2*bones+u[2],ic*4);
  if(pack.length!=4*(4+2*bones+u[2]+ic))abort();
  const float *vertex=(const float*)data.bytes;
  const uint32_t *index=u+4+2*bones+u[2];
  for(unsigned k=0;k<ic;k+=3){
   if(index[k]>=data.length/80)abort();
   bool both=vertex[20*index[k]+15]>.5f;
   if(spans.empty()||spans.back().twoSided!=both)spans.push_back({k,0,both});
   spans.back().count+=3;
  }
  auto cmd=[queue commandBuffer];
  auto enc=[cmd accelerationStructureCommandEncoder];
  for(unsigned b=0;b<bones;b++){
   auto geom=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
   geom.vertexBuffer=v;geom.vertexFormat=MTLAttributeFormatFloat3;geom.vertexStride=80;
   geom.indexType=MTLIndexTypeUInt32;geom.indexBuffer=ib;geom.indexBufferOffset=u[4+2*b]*4;
   geom.triangleCount=u[5+2*b]/3;geom.opaque=YES;offsets.push_back(geom.indexBufferOffset);
   auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];desc.geometryDescriptors=@[geom];
   auto sz=[device accelerationStructureSizesWithDescriptor:desc];
   A as=[device newAccelerationStructureWithSize:sz.accelerationStructureSize];if(!as)abort();
   [enc buildAccelerationStructure:as descriptor:desc scratchBuffer:temp(sz.buildScratchBufferSize) scratchBufferOffset:0];trees.push_back(as);
  }
  [enc endEncoding];wait(cmd);
 }
};
struct World{
 A tlas;B table,pose,prev;
 World(Cmd cmd,vector<Rig*>& models,const M* m,const M* old){
  vector<MTLAccelerationStructureInstanceDescriptor> instances;
  auto children=[NSMutableArray new];vector<Record> hits;
  for(auto model:models)for(unsigned j=0;j<model->bones;j++){
   auto& world=m[children.count];
   MTLAccelerationStructureInstanceDescriptor e={};e.mask=255;
   e.options=MTLAccelerationStructureInstanceOptionOpaque|MTLAccelerationStructureInstanceOptionDisableTriangleCulling;
   e.accelerationStructureIndex=children.count;
   for(int q=0;q<4;q++)for(int r=0;r<3;r++)e.transformationMatrix.columns[q].elements[r]=world.columns[q][r];
   instances.push_back(e);hits.push_back({model->v.gpuAddress,model->ib.gpuAddress+model->offsets[j],simd_transpose(simd_inverse(world))});
   [children addObject:model->trees[j]];
  }
  pose=buf(m,children.count*sizeof(M));prev=buf(old,children.count*sizeof(M));table=buf(hits.data(),hits.size()*sizeof(Record));
  auto desc=[MTLInstanceAccelerationStructureDescriptor descriptor];desc.instancedAccelerationStructures=children;desc.instanceCount=children.count;
  desc.instanceDescriptorBuffer=buf(instances.data(),instances.size()*sizeof(instances[0]));
  auto sz=[device accelerationStructureSizesWithDescriptor:desc];
  tlas=[device newAccelerationStructureWithSize:sz.accelerationStructureSize];if(!tlas)abort();
  auto enc=[cmd accelerationStructureCommandEncoder];
  [enc buildAccelerationStructure:tlas descriptor:desc scratchBuffer:temp(sz.buildScratchBufferSize) scratchBufferOffset:0];[enc endEncoding];
 }
};
void dispatch(id<MTLComputeCommandEncoder> e){
 [e dispatchThreads:MTLSizeMake(W,H,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];[e endEncoding];
}
int main(int argc,char**argv){@autoreleasepool{
 if(argc<4)return 1;
 device=MTLCreateSystemDefaultDevice();queue=[device newCommandQueue];folder=@(argv[1]);
 if(!device.supportsRaytracingFromRender||!device.supportsRaytracing||![device supportsTextureSampleCount:4])abort();
 NSError *err=nil;NSMutableString *src=[NSMutableString new];
 for(NSString* name in @[@"world.metal",@"stream.metal",@"MetalGuides.metal",@"MetalShutter.metal"]){
  NSString *f=[@(argv[2]) stringByAppendingPathComponent:name];
  NSString *source=[NSString stringWithContentsOfFile:f encoding:NSUTF8StringEncoding error:&err];
  if([name isEqualToString:@"world.metal"]){
   auto surface=[NSString stringWithContentsOfFile:[@(argv[2]) stringByAppendingPathComponent:@"surface.metal"] encoding:NSUTF8StringEncoding error:&err];
   source=[source stringByReplacingOccurrencesOfString:@"// Surface functions" withString:surface];
   auto weather=[NSString stringWithContentsOfFile:[@(argv[2]) stringByAppendingPathComponent:@"weather.metal"] encoding:NSUTF8StringEncoding error:&err];
   source=[source stringByReplacingOccurrencesOfString:@"// Weather goes here" withString:weather];
   auto airfield=[NSString stringWithContentsOfFile:[@(argv[2]) stringByAppendingPathComponent:@"airfield.metal"] encoding:NSUTF8StringEncoding error:&err];
   source=[source stringByReplacingOccurrencesOfString:@"// Airfield goes here" withString:airfield];
  }
  [src appendString:source];[src appendString:@"\n"];
 }
 auto lib=[device newLibraryWithSource:src options:nil error:&err];if(!lib){NSLog(@"%@",err);return 2;}
 auto function=[&](NSString*n){auto f=[lib newFunctionWithName:n];if(!f)abort();return f;};
 auto compute=[&](NSString*n){NSError*error=nil;auto p=[device newComputePipelineStateWithFunction:function(n) error:&error];if(!p){NSLog(@"%@",error);abort();}return p;};
 auto desc=[MTLRenderPipelineDescriptor new];desc.vertexFunction=function(@"airVertex");desc.fragmentFunction=function(@"airSurface");
 desc.rasterSampleCount=4;desc.depthAttachmentPixelFormat=MTLPixelFormatDepth32Float;
 auto fmt=MTLPixelFormatRGBA16Float;
 T ms[5],raw[5];
 for(int i=0;i<5;i++){desc.colorAttachments[i].pixelFormat=fmt;ms[i]=image(fmt,4);raw[i]=image(fmt);}
 auto pipe=[device newRenderPipelineStateWithDescriptor:desc error:&err];if(!pipe){NSLog(@"%@",err);return 3;}
 auto trailDesc=[MTLRenderPipelineDescriptor new];
 trailDesc.vertexFunction=function(@"trailVert");trailDesc.fragmentFunction=function(@"trailFrag");
 auto blend=trailDesc.colorAttachments[0];blend.pixelFormat=fmt;blend.blendingEnabled=YES;
 blend.sourceRGBBlendFactor=MTLBlendFactorOne;blend.sourceAlphaBlendFactor=MTLBlendFactorOne;
 blend.destinationRGBBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
 blend.destinationAlphaBlendFactor=MTLBlendFactorOneMinusSourceAlpha;
 auto field=[device newRenderPipelineStateWithDescriptor:trailDesc error:&err];
 if(!field){NSLog(@"%@",err);return 3;}
 auto lines=image(fmt);
 auto dd=[MTLDepthStencilDescriptor new];dd.depthWriteEnabled=YES;dd.depthCompareFunction=MTLCompareFunctionGreater;
 auto ds=[device newDepthStencilStateWithDescriptor:dd];auto depth=image(MTLPixelFormatDepth32Float,4);
 // Render the actual cloud field into a linear, prefiltered reflection map.
 auto probeDesc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:768 height:384 mipmapped:YES];
 probeDesc.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;probeDesc.storageMode=MTLStorageModePrivate;
 auto probe=[device newTextureWithDescriptor:probeDesc];
 auto environment=compute(@"skyCapture");
 auto noise=noiseMap(),hdr=image(fmt),denoised=image(fmt),sharp=image(fmt);
 auto plan=hybrid::Exposure::fast(.4f);
 auto clean=compute(@"smoothLight"),sky=compute(@"atmosphere"),guide=compute(@"buildGuides"),resolve=compute(@"resolve"),blur=compute(@(plan.kernel())),grade=compute(@"grade");
 hybrid::History history;history.prepare(device,W,H);
 auto pixels=[device newBufferWithLength:W*H*4 options:MTLResourceStorageModeShared];
 NSString* reel=@(argv[3]);
 NSArray *shots=[NSJSONSerialization JSONObjectWithData:file([reel stringByAppendingString:@".json"]) options:0 error:nil];
 const bool inspection=![reel isEqualToString:@"film"];
 FILE* times=nullptr;
 if(auto timing=getenv("ATLAS_TIMINGS")){
  times=fopen(timing,"wx");
  if(!times){perror("timing");return 5;}
  fprintf(times,"frame,cut,reset,gpu_ms,wall_ms\n");
 }
 fprintf(stderr,"native %dx%d @ 60 | fast | 1 centre | MSAA 4 | motion .40 | MetalFX %lux%lu | RT %s\n",W,H,
         (unsigned long)history.fx.outputTexture.width,(unsigned long)history.fx.outputTexture.height,device.name.UTF8String);
 if(history.fx.outputTexture.width!=W||history.fx.outputTexture.height!=H)abort();
 bool sample=argc>=5;int only=sample?atoi(argv[4]):-1;
 std::map<string,Rig*> loaded;
 int count=0;double start=CFAbsoluteTimeGetCurrent();
 for(NSDictionary* shot in shots)@autoreleasepool{
  int id=[shot[@"index"] intValue];if(only>=0&&id!=only)continue;
  vector<Rig*> models;size_t stride=64;
  for(NSString* name in shot[@"meshes"]){
   string key=name.UTF8String;
   if(!loaded.count(key))loaded[key]=new Rig(name);
   auto model=loaded[key];models.push_back(model);stride+=model->bones*sizeof(M);
  }
  auto ui=captions(shot);
  T finalSpan=nil;
  if(shot[@"duo"]){NSMutableDictionary *measure=[shot mutableCopy];measure[@"measure"]=@YES;finalSpan=captions(measure);}auto motion=file(shot[@"motion"]);
  int a=[shot[@"from"] intValue],b=[shot[@"to"] intValue];
  auto currents=file([shot[@"motion"] stringByAppendingString:@".air"]);
  constexpr size_t flowStride=196*sizeof(float);
  if(motion.length!=stride*(b-a)||currents.length!=flowStride*(b-a))abort();
  int key=std::clamp(a+int((b-a)*(argc>5?atof(argv[5]):.53)),a,b-1);
  int first=sample?std::max(a,key-2):a,stop=sample?key+1:b;
  if(inspection&&shot[@"testFirst"]){
   first=[shot[@"testFirst"] intValue];stop=[shot[@"testEnd"] intValue];
   if(first<a||stop>b||first>=stop)abort();
  }
  double gputime=0,shotStart=CFAbsoluteTimeGetCurrent();
  for(int frame=first;frame<stop;frame++)@autoreleasepool{
   double stepStart=CFAbsoluteTimeGetCurrent();
   bool reset=frame==first;
   auto ptr=(const uint8_t*)motion.bytes+stride*(frame-a);auto old=reset?ptr:ptr-stride;
   Lens c=camera((const F*)ptr,frame,shot);c.old=camera((const F*)old,reset?frame:frame-1,shot).stable;
   auto cmd=[queue commandBuffer];World w(cmd,models,(const M*)(ptr+64),(const M*)(old+64));
   auto skyPass=[cmd computeCommandEncoder];
   [skyPass setComputePipelineState:environment];[skyPass setTexture:noise atIndex:0];[skyPass setTexture:probe atIndex:1];
   [skyPass setBytes:&c length:sizeof(c) atIndex:0];
   [skyPass dispatchThreads:MTLSizeMake(probe.width,probe.height,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];[skyPass endEncoding];
   auto mip=[cmd blitCommandEncoder];[mip generateMipmapsForTexture:probe];[mip endEncoding];
   auto pass=[MTLRenderPassDescriptor renderPassDescriptor];
   for(int i=0;i<5;i++){auto rt=pass.colorAttachments[i];rt.texture=ms[i];rt.resolveTexture=raw[i];rt.loadAction=MTLLoadActionClear;rt.storeAction=MTLStoreActionMultisampleResolve;rt.clearColor=MTLClearColorMake(0,0,0,0);}
   pass.depthAttachment.texture=depth;pass.depthAttachment.loadAction=MTLLoadActionClear;pass.depthAttachment.storeAction=MTLStoreActionDontCare;pass.depthAttachment.clearDepth=0;
   auto draw=[cmd renderCommandEncoderWithDescriptor:pass];[draw setRenderPipelineState:pipe];[draw setDepthStencilState:ds];
   [draw setFrontFacingWinding:MTLWindingCounterClockwise];[draw setFragmentTexture:probe atIndex:0];
   [draw setVertexBytes:&c length:sizeof(c) atIndex:4];[draw setFragmentBytes:&c length:sizeof(c) atIndex:0];
   [draw setFragmentAccelerationStructure:w.tlas atBufferIndex:2];[draw setFragmentBuffer:w.table offset:0 atIndex:3];unsigned offset=0;
   for(auto m:models){
    for(auto t:m->trees)[draw useResource:t usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
    [draw useResource:m->v usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
    [draw useResource:m->ib usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
   }
   for(auto m:models){
    [draw setVertexBuffer:m->v offset:0 atIndex:0];[draw setVertexBuffer:m->links offset:0 atIndex:1];
    [draw setVertexBuffer:w.pose offset:offset atIndex:2];[draw setVertexBuffer:w.prev offset:offset atIndex:3];
    for(auto& span:m->spans){
     [draw setCullMode:span.twoSided?MTLCullModeNone:MTLCullModeBack];
     [draw drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:span.count indexType:MTLIndexTypeUInt32 indexBuffer:m->ib indexBufferOffset:4*span.first];
    }
    offset+=sizeof(M)*m->bones;
   }
   [draw endEncoding];
   auto begin=[&](PS ps){auto e=[cmd computeCommandEncoder];[e setComputePipelineState:ps];return e;};
   auto e=begin(clean);for(int i=0;i<3;i++)[e setTexture:raw[i] atIndex:i];[e setTexture:sharp atIndex:3];[e setTexture:raw[4] atIndex:4];dispatch(e);
   e=begin(sky);[e setTexture:sharp atIndex:0];[e setTexture:hdr atIndex:1];[e setTexture:noise atIndex:2];
   [e setBytes:&c length:sizeof(c) atIndex:0];[e setAccelerationStructure:w.tlas atBufferIndex:1];
   for(auto m:models)for(auto t:m->trees)[e useResource:t usage:MTLResourceUsageRead];dispatch(e);
   F arg={1,.035f,reset?1.f:0.f,.06f};e=begin(guide);
   [e setBytes:&arg length:sizeof(arg) atIndex:0];[e setTexture:hdr atIndex:0];for(int i=1;i<4;i++)[e setTexture:raw[i] atIndex:i];
   history.bindOutputs(e,4);dispatch(e);
   auto fx=history.encode(cmd,frame,id,c.view,c.proj,c.jit.xy,reset);
   e=begin(resolve);[e setTexture:hdr atIndex:0];[e setTexture:fx atIndex:1];[e setTexture:denoised atIndex:2];[e setTexture:raw[0] atIndex:3];[e setBytes:&arg length:sizeof(arg) atIndex:0];dispatch(e);
   e=begin(blur);plan.motion(e,denoised,history.fx.motionTexture,history.fx.depthTexture,sharp,c.jit.xy,reset);[e endEncoding];
   auto flow=(const float*)((const uint8_t*)currents.bytes+flowStride*(frame-a));
   // Only the two F-35B component names need callouts. Airflow stays visible for all aircraft.
   if(id==26){
     auto markers=[NSMutableArray array];
     for(unsigned k=0;k<int(flow[0]);k++){
       const float* cur=flow+4+16*k;
       int kind=cur[11];
       if(kind<0)continue;
       P p={cur[0],cur[1],cur[2]},d={cur[4],cur[5],cur[6]};
       float step=1.16;
       F clip=simd_mul(c.stable,vec(p+d*step,1));
       F xy=clip/clip.w;
       float x=640*(1+xy.x),y=360*(1-xy.y);
       NSString *msg=kind==1?@"转向喷口":@"升力风扇";
       [markers addObject:@{@"x":@(x),@"y":@(y),@"text":msg,@"sg":@1}];
     }
     ui=captions(shot,markers);
   }
   auto sweep=[MTLRenderPassDescriptor renderPassDescriptor];auto rt=sweep.colorAttachments[0];
   rt.texture=lines;rt.loadAction=MTLLoadActionClear;rt.storeAction=MTLStoreActionStore;
   rt.clearColor=MTLClearColorMake(0,0,0,0);
   auto vectors=[cmd renderCommandEncoderWithDescriptor:sweep];
   if(flow[0]>0){
    [vectors setRenderPipelineState:field];
    [vectors setVertexBytes:&c length:sizeof(c) atIndex:0];
    [vectors setVertexBytes:flow+4 length:sizeof(float)*16*int(flow[0]) atIndex:1];
    [vectors setFragmentTexture:raw[3] atIndex:0];[vectors setFragmentTexture:raw[0] atIndex:1];
    [vectors drawPrimitives:MTLPrimitiveTypeTriangleStrip vertexStart:0 vertexCount:194 instanceCount:32*int(flow[0])];
   }
   [vectors endEncoding];
   e=begin(grade);[e setTexture:raw[4] atIndex:4];[e setTexture:lines atIndex:3];[e setTexture:sharp atIndex:0];[e setTexture:finalSpan&&frame-a>=int(.43*(b-a))?finalSpan:ui atIndex:1];[e setTexture:raw[0] atIndex:2];[e setBuffer:pixels offset:0 atIndex:0];[e setBytes:&c length:sizeof(c) atIndex:1];dispatch(e);
   wait(cmd);gputime+=cmd.GPUEndTime-cmd.GPUStartTime;
   if(times){
    fprintf(times,"%d,%d,%d,%.5f,%.5f\n",frame,id,int(reset),1000*(cmd.GPUEndTime-cmd.GPUStartTime),1000*(CFAbsoluteTimeGetCurrent()-stepStart));
    if(frame%6==0||frame==stop-1)fflush(times);
   }
   if((!sample||frame==key)&&(!inspection||![shot[@"lastOnly"] boolValue]||frame==stop-1)){
    if(fwrite(pixels.contents,1,W*H*4,stdout)!=W*H*4)return 4;
    count++;
   }
  }
  fprintf(stderr,"shot %d  frames %d  gpu %.2f ms/frame  elapsed %.2fs  total %.2fs\n",id,stop-first,gputime*1000/(stop-first),CFAbsoluteTimeGetCurrent()-shotStart,CFAbsoluteTimeGetCurrent()-start);
  for(auto iter=loaded.begin();iter!=loaded.end();){
   if(std::find(models.begin(),models.end(),iter->second)==models.end()){delete iter->second;iter=loaded.erase(iter);}else ++iter;
  }
 }
 for(auto& pair:loaded)delete pair.second;
 if(times)fclose(times);
 fprintf(stderr,"delivered %d frames\n",count);
 return count>0?0:5;
}}
