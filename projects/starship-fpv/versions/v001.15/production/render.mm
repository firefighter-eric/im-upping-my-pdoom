// v001.15 · 2160 × 3840 native MetalFX. stdout is raw video exclusively in capture mode.
#import <MetalFX/MetalFX.h>
#include <simd/simd.h>
#include <memory>
#include <numeric>
#include <thread>
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <algorithm>
#include <atomic>
#include <array>
#include <chrono>
#include <cstdio>
#include <fstream>
#include <stdexcept>
#include <string>
#include <sstream>
#include <vector>

using namespace std;
using Texture = id<MTLTexture>;
using Pipeline = id<MTLComputePipelineState>;
using Buffer = id<MTLBuffer>;
using Device = id<MTLDevice>;
constexpr int subframes = SHUTTER_STEPS;
static_assert(subframes>0 && subframes%2==1);
constexpr MTLPixelFormat fp = MTLPixelFormatRGBA16Float;

struct Cue { float data[820]; };
struct Mesh {
    Buffer v, i, surface;
    uint32_t count = 0;
    void read(Device d, string path, bool detailed) {
        ifstream in(path, ios::binary);
        in.exceptions(ios::badbit | ios::failbit);
        uint32_t vertices;
        in.read(reinterpret_cast<char *>(&vertices), 4);
        in.read(reinterpret_cast<char *>(&count), 4);
        if (!vertices || !count || count % 3 || vertices > 16000000 || count > 45000000)
            throw runtime_error("Invalid mesh " + path);
        v = [d newBufferWithLength:vertices * 44ull options:MTLResourceStorageModeShared];
        i = [d newBufferWithLength:count * 4ull options:MTLResourceStorageModeShared];
        in.read(static_cast<char *>(v.contents), v.length);
        in.read(static_cast<char *>(i.contents), i.length);
        surface = [d newBufferWithLength:vertices * 2ull options:MTLResourceStorageModeShared];
        auto dst = static_cast<unsigned char *>(surface.contents);
        if (detailed) {
            const string base=path.substr(0,path.size()-5);
            ifstream families(base+".surface",ios::binary);
            vector<uint8_t> ids(vertices);
            if(!families.read(reinterpret_cast<char *>(ids.data()),vertices))
                throw runtime_error("Missing finish for "+base);
            for(size_t j=0;j<vertices;j++) {
                dst[2*j]=ids[j];
                dst[2*j+1]=255;
            }
        } else {
            for (size_t j=0;j<vertices;j++) {
                dst[2*j]=0;
                dst[2*j+1]=255;
            }
        }
    }
};
#include "scene.h"
static void fail(NSString *msg) { throw runtime_error(msg.UTF8String ?: "Metal error"); }
using Clock=chrono::steady_clock;
using Cmd=id<MTLCommandBuffer>;
using RenderPipeline=id<MTLRenderPipelineState>;
static double seconds(Clock::time_point start){return chrono::duration<double>(Clock::now()-start).count();}
static constexpr auto rw=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
static constexpr auto rt=MTLTextureUsageRenderTarget|MTLTextureUsageShaderRead;
struct alignas(8) SampleFrame {
    simd_float2 jitter;
    uint32_t index,reset;
    simd_float2 size;
    float rate;
    uint32_t padding;
};
static_assert(sizeof(SampleFrame)==32);
static float halton(int n,int base){
    float x=0,f=1;
    while(n){f/=base;x+=f*(n%base);n/=base;}
    return x;
}
static id<MTLLibrary> compileMetal(Device d,const string &src){
    if(!d || !d.supportsRaytracing || !d.supportsShaderBarycentricCoordinates ||
       ![MTLFXTemporalDenoisedScalerDescriptor supportsDevice:d])
        fail(@"Needs Metal ray tracing, barycentrics and MetalFX Temporal Denoised Scaling");
    NSError *err=nil;
    NSString *code=[NSString stringWithContentsOfFile:@(src.c_str()) encoding:NSUTF8StringEncoding error:&err];
    if(!code)fail(err.localizedDescription);
    auto lib=[d newLibraryWithSource:code options:nil error:&err];
    if(!lib)fail(err.localizedDescription);
    if(err)fprintf(stderr,"%s\n",err.localizedDescription.UTF8String);
    return lib;
}
struct Film {
    Device device;
    id<MTLCommandQueue> queue;
    id<MTLLibrary> shaders;
    array<Mesh,11> models;
    vector<array<Cue,subframes>> cues = vector<array<Cue,subframes>>(3474);
    SceneAS scene;
    id<MTLFXTemporalDenoisedScaler> fx;
    RenderPipeline drawHero;
    id<MTLDepthStencilState> depthTest;
    Buffer linear;
    size_t pitch=0;
    Texture result,terrain,negative,highlights,reflectionMap,visibility,zbuffer,directInfo;
    Pipeline illuminate,probe,resolve,optics,highlightPass;
    static constexpr int width=2160,height=3840;
    int iw,ih;
    int last=-100;
    bool breakdown=false;
    Texture image(MTLPixelFormat format,MTLTextureUsage usage,int w,int h,bool cpu=false,bool pyramid=false){
        auto t=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:pyramid];
        t.usage=usage;
        t.storageMode=cpu?MTLStorageModeShared:MTLStorageModePrivate;
        auto obj=[device newTextureWithDescriptor:t];
        if(!obj)fail(@"Cannot allocate texture");
        return obj;
    }
    Pipeline kernel(NSString *fn) {
        NSError *err = nil;
        auto function = [shaders newFunctionWithName:fn];
        if (!function)
            fail(fn);
        auto p = [device newComputePipelineStateWithFunction:function error:&err];
        if (!p)
            fail(err.localizedDescription);
        return p;
    }
    // The upstream lattice now lives in world space, below and around the pad.
    static constexpr int nx = 320, ny = 384, nz = 152;
    using Blobs = array<array<float, 8>, 64>;
    array<Blobs, 2> blobs;
    Pipeline density, light, cellular;
    Texture field, shadow, cells, randomMap, cirrus, cirrusLight;
    Texture volume(MTLPixelFormat format, int w = nx, int h = ny, int d = nz, bool cpu = false) {
        auto t = [MTLTextureDescriptor new];
        t.textureType = MTLTextureType3D;
        t.pixelFormat = format;
        t.width = w;
        t.height = h;
        t.depth = d;
        t.storageMode = cpu ? MTLStorageModeShared : MTLStorageModePrivate;
        t.usage = cpu ? MTLTextureUsageShaderRead : (MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite);
        Texture tex = [device newTextureWithDescriptor:t];
        if (!tex)
            fail(@"Cannot allocate volume");
        return tex;
    }
    void atmospherics(const string &data) {
        ifstream in(data + "/volume.bin", ios::binary);
        if (!in.read(reinterpret_cast<char *>(blobs.data()), sizeof(blobs)))
            fail(@"Missing volume curves");
        cellular = kernel(@"worley");
        density = kernel(@"densityMap");
        light = kernel(@"lightMap");
        field = volume(MTLPixelFormatRG16Float,nx/4,ny/4,nz/4);
        shadow = volume(MTLPixelFormatR16Float,nx/4,ny/4,nz/4);
        cirrus = volume(MTLPixelFormatRG16Float);
        cirrusLight = volume(MTLPixelFormatR16Float);
        const int size = 128;
        randomMap = volume(MTLPixelFormatRGBA8Unorm, size, size, size, true);
        vector<uint32_t> bytes(size * size * size);
        uint32_t rnd = 4126737;
        for (auto &word : bytes) {
            rnd ^= rnd << 13;
            rnd ^= rnd >> 17;
            rnd ^= rnd << 5;
            word = rnd;
        }
        [randomMap replaceRegion:MTLRegionMake3D(0, 0, 0, size, size, size)
                     mipmapLevel:0
                           slice:0
                       withBytes:bytes.data()
                     bytesPerRow:size * 4
                   bytesPerImage:size * size * 4];
        const int dim = 192;
        cells = volume(MTLPixelFormatR16Float, dim, dim, dim);
        auto buffer = [queue commandBuffer];
        auto enc = [buffer computeCommandEncoder];
        [enc setComputePipelineState:cellular];
        [enc setTexture:randomMap atIndex:0];
        [enc setTexture:cells atIndex:1];
        [enc dispatchThreads:MTLSizeMake(dim, dim, dim) threadsPerThreadgroup:MTLSizeMake(8, 8, 2)];
        [enc endEncoding];
        [buffer commit];
    }
    void smoke(id<MTLCommandBuffer> buffer, int frame) {
        auto &lobes = blobs[frame<0 ? 0 : 1];
        Texture v=frame<0 ? cirrus:field;
        auto enc = [buffer computeCommandEncoder];
        [enc setBytes:&frame length:sizeof(frame) atIndex:0];
        [enc setBytes:&lobes length:sizeof(lobes) atIndex:1];
        [enc setTexture:randomMap atIndex:0];
        [enc setTexture:frame<0 ? cirrus : field atIndex:1];
        [enc setTexture:frame<0 ? cirrusLight : shadow atIndex:2];
        [enc setTexture:cells atIndex:4];
        [enc setComputePipelineState:density];
        [enc dispatchThreads:MTLSizeMake(v.width,v.height,v.depth) threadsPerThreadgroup:MTLSizeMake(8, 8, 2)];
        [enc setComputePipelineState:light];
        [enc dispatchThreads:MTLSizeMake(v.width,v.height,v.depth) threadsPerThreadgroup:MTLSizeMake(8, 8, 2)];
        [enc endEncoding];
    }
    Film(string data,string src):iw(width),ih(height){
        device=MTLCreateSystemDefaultDevice();
        shaders=compileMetal(device,src);
        queue=[device newCommandQueue];
        if(!queue)fail(@"No Metal queue");
        fprintf(stderr,"%s · %dx%d -> %dx%d · MTLFXTemporalDenoisedScaler\n",device.name.UTF8String,iw,ih,width,height);
        setup();
        atmospherics(data);
        auto rgba = [&](int w,int h, bool mips) {
            auto t = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm
                     width:w height:h mipmapped:mips];
            t.storageMode = MTLStorageModeShared;
            t.usage = MTLTextureUsageShaderRead;
            return [device newTextureWithDescriptor:t];
        };
        terrain = rgba(4096,2024,true);
        vector<uint8_t> pixels(4096 * 2024 * 4);
        ifstream fg(data + "/coast.rgba", ios::binary);
        if (!fg.read(reinterpret_cast<char *>(pixels.data()), pixels.size()))
            fail(@"Missing coast texture");
        [terrain replaceRegion:MTLRegionMake2D(0,0,4096,2024) mipmapLevel:0
                     withBytes:pixels.data() bytesPerRow:4096*4];
        auto buffer = [queue commandBuffer];
        auto blit = [buffer blitCommandEncoder];
        [blit generateMipmapsForTexture:terrain];
        [blit endEncoding];
        smoke(buffer,-1);
        [buffer commit];
        [buffer waitUntilCompleted];
        if(buffer.error)fail(buffer.error.localizedDescription);
        int idx = 0;
        for (const auto &name : {"ground", "left", "right", "booster", "terrain", "bank", "farStack", "farShip", "farB23", "stack", "ship"})
        {
            if(idx<=5 || idx>=9)models[idx].read(device, data + "/" + name + ".mesh",idx<4 || idx>=9);
            idx++;
        }
        scene.build(device,queue,models);
        ifstream in(data + "/cues.bin", ios::binary);
        if (!in.read(reinterpret_cast<char *>(cues.data()), sizeof(cues[0])*cues.size()))
            fail(@"Missing cues");
    }
    RenderPipeline graphics(NSString *vs,NSString *fs,MTLPixelFormat format,bool depth){
        auto desc=[MTLRenderPipelineDescriptor new];
        desc.vertexFunction=[shaders newFunctionWithName:vs];
        desc.fragmentFunction=[shaders newFunctionWithName:fs];
        desc.colorAttachments[0].pixelFormat=format;
        if(depth)desc.depthAttachmentPixelFormat=MTLPixelFormatDepth32Float;
        NSError *error=nil;
        auto p=[device newRenderPipelineStateWithDescriptor:desc error:&error];
        if(!p)fail(error.localizedDescription);
        return p;
    }
    void setup(){
        drawHero=graphics(@"heroVertex",@"heroFragment",MTLPixelFormatRG32Uint,true);
        auto depth=[MTLDepthStencilDescriptor new];
        depth.depthCompareFunction=MTLCompareFunctionGreater;
        depth.depthWriteEnabled=YES;
        depthTest=[device newDepthStencilStateWithDescriptor:depth];
        illuminate=kernel(@"hybridLighting");
        probe=kernel(@"lightProbe");
        resolve=kernel(@"shutter");
        optics=kernel(@"lens");
        highlightPass=kernel(@"highlightPass");
        // A linear, shared texture avoids the implicit detiling and
        // synchronization inside getBytes on the integrated GPU.
        auto fmt=MTLPixelFormatRGBA8Unorm;
        size_t align=[device minimumLinearTextureAlignmentForPixelFormat:fmt];
        pitch=((width*4+align-1)/align)*align;
        linear=[device newBufferWithLength:pitch*height options:MTLResourceStorageModeShared];
        auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fmt width:width height:height mipmapped:NO];
        desc.usage=rw;
        desc.storageMode=MTLStorageModeShared;
        result=[linear newTextureWithDescriptor:desc offset:0 bytesPerRow:pitch];
        if(!result)fail(@"Unable to share the film buffer");
        negative=image(fp,rw,width,height);
        highlights=image(fp,rw,width,height,false,true);
        reflectionMap=image(fp,rw,576,288,false,true);
        directInfo=image(fp,rw,iw,ih);
        visibility=image(MTLPixelFormatRG32Uint,rt,iw,ih);
        zbuffer=image(MTLPixelFormatDepth32Float,rt,iw,ih);
        auto x=[MTLFXTemporalDenoisedScalerDescriptor new];
        x.inputWidth=iw; x.inputHeight=ih;
        x.outputWidth=width; x.outputHeight=height;
        x.colorTextureFormat=fp;
        x.depthTextureFormat=MTLPixelFormatR32Float;
        x.normalTextureFormat=fp;
        x.roughnessTextureFormat=MTLPixelFormatR16Float;
        x.diffuseAlbedoTextureFormat=fp;
        x.specularAlbedoTextureFormat=fp;
        x.motionTextureFormat=MTLPixelFormatRG16Float;
        x.outputTextureFormat=fp;
        x.specularHitDistanceTextureEnabled=YES;
        x.specularHitDistanceTextureFormat=MTLPixelFormatR16Float;
        x.reactiveMaskTextureEnabled=YES;
        x.reactiveMaskTextureFormat=MTLPixelFormatR8Unorm;
        x.denoiseStrengthMaskTextureEnabled=YES;
        x.denoiseStrengthMaskTextureFormat=MTLPixelFormatR8Unorm;
        x.autoExposureEnabled=NO;
        x.requiresSynchronousInitialization=YES;
        fx=[x newTemporalDenoisedScalerWithDevice:device];
        if(!fx)fail(@"MetalFX cannot create this configuration");
        fx.preExposure=1.f;
        fx.motionVectorScaleX=fx.motionVectorScaleY=1.f;
        fx.depthReversed=YES;
        fx.colorTexture=image(fp,rw|fx.colorTextureUsage,iw,ih);
        fx.depthTexture=image(x.depthTextureFormat,rw|fx.depthTextureUsage,iw,ih);
        fx.normalTexture=image(fp,rw|fx.normalTextureUsage,iw,ih);
        fx.roughnessTexture=image(x.roughnessTextureFormat,rw|fx.roughnessTextureUsage,iw,ih);
        fx.diffuseAlbedoTexture=image(fp,rw|fx.diffuseAlbedoTextureUsage,iw,ih);
        fx.specularAlbedoTexture=image(fp,rw|fx.specularAlbedoTextureUsage,iw,ih);
        fx.motionTexture=image(x.motionTextureFormat,rw|fx.motionTextureUsage,iw,ih);
        fx.specularHitDistanceTexture=image(x.specularHitDistanceTextureFormat,rw|fx.specularHitDistanceTextureUsage,iw,ih);
        fx.reactiveMaskTexture=image(x.reactiveMaskTextureFormat,rw|fx.reactiveMaskTextureUsage,iw,ih);
        fx.denoiseStrengthMaskTexture=image(x.denoiseStrengthMaskTextureFormat,rw|fx.denoiseStrengthMaskTextureUsage,iw,ih);
        fx.outputTexture=image(fp,rw|fx.outputTextureUsage,width,height);
    }
    // Stable non-jittered projection. View space points forward along +Z.
    static simd_float3 xyz(const float *a){return {a[0],a[1],a[2]};}
    void camera(const Cue &c,const SampleFrame &s){
        const float *x=c.data;
        auto e=xyz(x),r=xyz(x+4),u=xyz(x+8),d=xyz(x+12);
        fx.worldToViewMatrix=simd_matrix(
            simd_make_float4(r.x,u.x,d.x,0.f),
            simd_make_float4(r.y,u.y,d.y,0.f),
            simd_make_float4(r.z,u.z,d.z,0.f),
            simd_make_float4(-simd_dot(r,e),-simd_dot(u,e),-simd_dot(d,e),1.f));
        const float sy=1.f/x[3],sx=sy*16.f/9.f;
        fx.viewToClipMatrix=simd_matrix(
            simd_make_float4(sx,0.f,0.f,0.f),simd_make_float4(0.f,sy,0.f,0.f),
            simd_make_float4(-sx*x[15],-sy*x[11],0.f,1.f),simd_make_float4(0.f,0.f,.16f,0.f));
        // s.jitter is a ray sample offset. Projected geometry shifts
        // the other way in pixel coordinates. MetalFX gets that shift.
        fx.jitterOffsetX=-s.jitter.x;
        fx.jitterOffsetY=-s.jitter.y;
        fx.shouldResetHistory=s.reset;
    }
    void raster(Cmd buffer,const Cue &c,const SampleFrame &s){
        int index=int(c.data[18]),type=int(c.data[20+index*20+11]);
        if(index<0 || index>=int(c.data[19]) || type<1 || type>3)fail(@"Invalid focus");
        auto &m=models[SceneAS::modelIds[4+type]];
        auto pass=[MTLRenderPassDescriptor renderPassDescriptor];
        pass.colorAttachments[0].texture=visibility;
        pass.colorAttachments[0].loadAction=MTLLoadActionClear;
        pass.colorAttachments[0].storeAction=MTLStoreActionStore;
        pass.colorAttachments[0].clearColor=MTLClearColorMake(0,0,0,0);
        pass.depthAttachment.texture=zbuffer;
        pass.depthAttachment.loadAction=MTLLoadActionClear;
        pass.depthAttachment.storeAction=MTLStoreActionStore;
        pass.depthAttachment.clearDepth=0.0;
        auto enc=[buffer renderCommandEncoderWithDescriptor:pass];
        enc.label=@"Rasterize visible subject";
        [enc setRenderPipelineState:drawHero];
        [enc setDepthStencilState:depthTest];
        [enc setCullMode:MTLCullModeNone];
        [enc setVertexBuffer:m.v offset:0 atIndex:0];
        [enc setVertexBytes:&c length:sizeof(c) atIndex:1];
        [enc setVertexBytes:&s length:sizeof(s) atIndex:2];
        [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:m.count
             indexType:MTLIndexTypeUInt32 indexBuffer:m.i indexBufferOffset:0];
        [enc endEncoding];
    }
    void bind(id<MTLComputeCommandEncoder> enc,const Cue &c){
        [enc setBytes:&c length:sizeof(c) atIndex:0];
        scene.bind(enc,0);
        [enc setTexture:terrain atIndex:0];
        [enc setTexture:field atIndex:1];
        [enc setTexture:shadow atIndex:2];
        [enc setTexture:cells atIndex:3];
        [enc setTexture:cirrus atIndex:4];
        [enc setTexture:cirrusLight atIndex:5];
        [enc setTexture:reflectionMap atIndex:6];
    }
    void generateMips(Cmd buffer,Texture t){
        auto blit=[buffer blitCommandEncoder];
        [blit generateMipmapsForTexture:t];
        [blit endEncoding];
    }

    void opticsPass(Cmd buffer,const Cue &c,const SampleFrame &s,int index){
        MTLSize size=MTLSizeMake(width,height,1),group=MTLSizeMake(16,8,1);
        auto blur=[buffer computeCommandEncoder];
        [blur setComputePipelineState:resolve];
        [blur setBytes:&s length:sizeof(s) atIndex:0];
        [blur setTexture:fx.outputTexture atIndex:0];
        [blur setTexture:fx.motionTexture atIndex:1];
        [blur setTexture:fx.depthTexture atIndex:2];
        [blur setTexture:negative atIndex:3];
        [blur setTexture:directInfo atIndex:4];
        [blur setTexture:fx.colorTexture atIndex:5];
        [blur dispatchThreads:size threadsPerThreadgroup:group];
        [blur endEncoding];
        auto extract=[buffer computeCommandEncoder];
        [extract setComputePipelineState:highlightPass];
        [extract setTexture:negative atIndex:0];
        [extract setTexture:highlights atIndex:1];
        [extract dispatchThreads:size threadsPerThreadgroup:group];
        [extract endEncoding];
        generateMips(buffer,highlights);
        auto enc=[buffer computeCommandEncoder];
        [enc setComputePipelineState:optics];
        [enc setBytes:&c length:sizeof(c) atIndex:0];
        [enc setBytes:&index length:sizeof(index) atIndex:1];
        [enc setTexture:negative atIndex:0];
        [enc setTexture:result atIndex:1];
        [enc setTexture:highlights atIndex:2];
        [enc dispatchThreads:size threadsPerThreadgroup:group];
        [enc endEncoding];
    }
    static double finish(Cmd buffer){
        [buffer waitUntilCompleted];
        if(buffer.status!=MTLCommandBufferStatusCompleted)fail(buffer.error.localizedDescription);
        return 1000.*(buffer.GPUEndTime-buffer.GPUStartTime);
    }
    void split(Cmd __strong &buffer,const char *label){
        if(!breakdown)return;
        [buffer commit];
        fprintf(stderr," %s %.3f",label,finish(buffer));
        buffer=[queue commandBuffer];
    }
    // A held first pose initializes the history before output frame zero.
    // Negative ticks index the Halton sequence, never the flight timeline.
    Cmd submit(int tick){
        int index=max(0,tick);
        Cmd buffer=[queue commandBuffer];
        const Cue &c=cues.at(index)[subframes/2];
        int prior=max(0,last);
        int gap=tick-last;
        bool reset=gap!=1 || c.data[17]!=cues.at(prior)[subframes/2].data[17];
        const Cue &prev=reset ? c:cues[prior][subframes/2];
        int j=(tick+32)%32+1;
        SampleFrame s={{.5f-halton(j,2),.5f-halton(j,3)},uint32_t(tick<0?tick+128:tick),uint32_t(reset),
                       {float(iw),float(ih)},reset?1.f:1.f/float(gap),0};
        scene.update(buffer,c,0);
        smoke(buffer,index);
        split(buffer,"vol");
        raster(buffer,c,s);
        split(buffer,"raster");
        auto map=[buffer computeCommandEncoder];
        [map setComputePipelineState:probe];
        bind(map,c);
        [map dispatchThreads:MTLSizeMake(reflectionMap.width,reflectionMap.height,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
        [map endEncoding];
        generateMips(buffer,reflectionMap);
        split(buffer,"probe");
        auto enc=[buffer computeCommandEncoder];
        enc.label=@"Visibility, GGX, traced shadows and reflections, atmosphere";
        [enc setComputePipelineState:illuminate];
        bind(enc,c);
        [enc setBytes:&s length:sizeof(s) atIndex:1];
        [enc setBytes:&prev length:sizeof(prev) atIndex:4];
        [enc setTexture:visibility atIndex:7];
        [enc setTexture:zbuffer atIndex:8];
        [enc setTexture:fx.colorTexture atIndex:9];
        [enc setTexture:fx.depthTexture atIndex:10];
        [enc setTexture:fx.motionTexture atIndex:11];
        [enc setTexture:fx.normalTexture atIndex:12];
        [enc setTexture:fx.diffuseAlbedoTexture atIndex:13];
        [enc setTexture:fx.specularAlbedoTexture atIndex:14];
        [enc setTexture:fx.roughnessTexture atIndex:15];
        [enc setTexture:fx.specularHitDistanceTexture atIndex:16];
        [enc setTexture:fx.reactiveMaskTexture atIndex:17];
        [enc setTexture:fx.denoiseStrengthMaskTexture atIndex:18];
        [enc setTexture:directInfo atIndex:19];
        [enc dispatchThreads:MTLSizeMake(iw,ih,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
        [enc endEncoding];
        split(buffer,"light");
        camera(c,s);
        [fx encodeToCommandBuffer:buffer];
        split(buffer,"MetalFX");
        opticsPass(buffer,c,s,index);
        [buffer commit];
        last=tick;
        return buffer;
    }
    double render(int index,uint8_t *bytes){
        double ms=finish(submit(index));
        if(breakdown)fprintf(stderr," lens %.3f\n",ms);
        if(bytes){
            auto p=static_cast<uint8_t *>(linear.contents);
            if(pitch==width*4)memcpy(bytes,p,height*pitch);
            else for(int y=0;y<height;y++)memcpy(bytes+4*width*y,p+y*pitch,4*width);
        }
        return ms;
    }
};

static void validateVisibility(Film &film) {
    auto validate=film.kernel(@"checkVisibility");
    printf("source_frame,union,coverage_delta,depth_delta_gt_2cm,primitive_delta,wrong_actor,world_delta_gt_2cm,non_finite_hdr\n");
    for(int f:{120,300,640,893,1150,1315,1552,2219,2340,2488,2545,2739,2740,2804,3305,3430,3473}) @autoreleasepool {
        film.last=-100;
        for(int i=f-4;i<=f;i++)film.render(i,nullptr);
        auto cb=[film.queue commandBuffer];
        auto counts=[film.device newBufferWithLength:7*sizeof(uint32_t) options:MTLResourceStorageModeShared];
        memset(counts.contents,0,counts.length);
        auto enc=[cb computeCommandEncoder];
        [enc setComputePipelineState:validate];
        auto &c=film.cues[f][subframes/2];
        int j=f%32+1;
        SampleFrame s={{.5f-halton(j,2),.5f-halton(j,3)},uint32_t(f),0u,
                       {float(film.iw),float(film.ih)},1.f,0};
        [enc setBytes:&c length:sizeof(c) atIndex:0];
        [enc setBytes:&s length:sizeof(s) atIndex:1];
        film.scene.bind(enc,0);
        [enc setBuffer:counts offset:0 atIndex:4];
        [enc setTexture:film.visibility atIndex:0];
        [enc setTexture:film.zbuffer atIndex:1];
        [enc setTexture:film.fx.outputTexture atIndex:2];
        [enc dispatchThreads:MTLSizeMake(film.width,film.height,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
        [enc endEncoding];
        [cb commit]; Film::finish(cb);
        printf("%d",f);
        const auto *n=static_cast<const uint32_t *>(counts.contents);
        for(int k=0;k<7;k++)printf(",%u",n[k]);
        printf("\n");
        if(!n[0] || n[4] || n[6])throw runtime_error("Bad subject or MetalFX response");
    }
}
static constexpr int preroll=16;
static void outFrame(const vector<uint8_t> &rgba){
    if(fwrite(rgba.data(),1,rgba.size(),stdout)!=rgba.size())throw runtime_error("Encoder stopped reading");
}
static void capture(Film &film,const string &file){
    FILE *log=fopen(file.c_str(),"wx");
    if(!log)throw runtime_error("Timing record must have a new filename");
    fprintf(log,"frame,warmup,focus,vehicles,gpu_ms,wall_ms\n");
    vector<uint8_t> rgba(Film::width*Film::height*4);
    auto start=Clock::now();
    for(int frame=-preroll;frame<int(film.cues.size());frame++)@autoreleasepool{
        const Cue &c=film.cues[max(0,frame)][subframes/2];
        auto t=Clock::now();
        double gpu=film.render(frame,frame<0?nullptr:rgba.data());
        double ms=seconds(t)*1000.;
        fprintf(log,"%d,%d,%d,%d,%.6f,%.6f\n",frame,int(frame<0),int(c.data[17]),int(c.data[19]),gpu,ms);
        if(frame<0)continue;
        outFrame(rgba);
        if(frame%300==299 || frame+1==int(film.cues.size())){
            fflush(log);
            fprintf(stderr,"%4d/%zu frames · %5.1f s of flight · %6.2f s including readback and pipe\n",
                    frame+1,film.cues.size(),(frame+1)/60.,seconds(start));
        }
    }
    if(fclose(log) || fflush(stdout))throw runtime_error("Error finalizing capture");
}
static void inspect(Film &film,const string &selection,int count){
    vector<uint8_t> pixels(Film::width*Film::height*4);
    istringstream tokens(selection);
    string token;
    while(getline(tokens,token,',')){
        int first=stoi(token);
        if(first<0 || count<1 || count>90 || first+count>int(film.cues.size()))
            throw runtime_error("Out-of-range inspection");
        film.last=-100;
        for(int f=first-preroll;f<first+count;f++)@autoreleasepool{
            double ms=film.render(f,f<first?nullptr:pixels.data());
            if(f>=first)outFrame(pixels);
            if(f==first)fprintf(stderr,"f%d GPU %.2f ms\n",f,ms);
        }
    }
}
int main(int argc,char **argv){
    @autoreleasepool {
        try{
            if(argc<4)throw runtime_error("Use render.mjs to select a capture or inspection");
            string mode=argv[1];
            auto start=Clock::now();
            Film film(argv[2],argv[3]);
            if(film.iw!=Film::width || film.ih!=Film::height ||
               film.result.width!=2160 || film.result.height!=3840 ||
               film.visibility.width!=Film::width || film.visibility.height!=Film::height ||
               film.fx.colorTexture.width!=Film::width || film.fx.colorTexture.height!=Film::height ||
               film.fx.outputTexture.width!=Film::width || film.fx.outputTexture.height!=Film::height)
                throw runtime_error("MetalFX native resolution mismatch");
            fprintf(stderr,"Scene ready in %.3f s\n",seconds(start));
            if(mode=="--validate" && argc==4)validateVisibility(film);
            else if(mode=="--inspect" && argc==6)inspect(film,argv[4],stoi(argv[5]));
            else if(mode=="--capture" && argc==5)capture(film,argv[4]);
            else throw runtime_error("Invalid mode");
            return 0;
        }catch(const exception &err){
            fprintf(stderr,"%s\n",err.what());
            return 1;
        }
    }
}
