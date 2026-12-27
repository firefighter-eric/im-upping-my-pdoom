// Adapted from the Flight 16 Metal exporter. Projection changes on every shutter sample.
// Keep stdout strictly raw RGBA8 so a partial render can also be piped to ffmpeg.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <algorithm>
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
constexpr int subframes = 7, samples = 4, mapSize = 4096;
constexpr MTLPixelFormat fp = MTLPixelFormatRGBA16Float;
constexpr MTLPixelFormat depth = MTLPixelFormatDepth32Float;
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
            ifstream families(base+".surface",ios::binary), occlusion(base+".ao",ios::binary);
            vector<uint8_t> ids(vertices);
            vector<float> ao(vertices);
            if(!families.read(reinterpret_cast<char *>(ids.data()),vertices) ||
               !occlusion.read(reinterpret_cast<char *>(ao.data()),4ull*vertices))
                throw runtime_error("Missing finish or visibility for "+base);
            for (size_t j=0;j<vertices;j++) {
                dst[2*j]=ids[j];
                dst[2*j+1]=uint8_t(clamp(ao[j],0.f,1.f)*255+.5f);
            }
        } else {
            for (size_t j=0;j<vertices;j++) {
                dst[2*j]=0;
                dst[2*j+1]=255;
            }
        }
    }
};
#include "tower.h"
static void fail(NSString *msg) { throw runtime_error(msg.UTF8String ?: "Metal error"); }
struct Film {
    Device device;
    id<MTLCommandQueue> queue;
    id<MTLLibrary> shaders;
    id<MTLDepthStencilState> zTest;
    id<MTLRenderPipelineState> draw, sun;
    array<Mesh, 11> models;
    Texture z, color, result, map, terrain, scene, distance;
    vector<array<Cue,subframes>> cues = vector<array<Cue,subframes>>(2760);
    Pipeline composite, optics, reflectScene;
    TowerAS tower;
    Texture environment;
    static constexpr int probeW=512, probeH=256;
    Texture negative;
    int width, height;
    Texture image(MTLPixelFormat format, MTLTextureUsage usage, int aa = 1, bool cpu = false) {
        auto tex = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
                                                                      width:width
                                                                     height:height
                                                                  mipmapped:NO];
        if (aa != 1) {
            tex.textureType = MTLTextureType2DMultisample;
            tex.sampleCount = aa;
        }
        tex.usage = usage;
        tex.storageMode = cpu ? MTLStorageModeShared : MTLStorageModePrivate;
        Texture t = [device newTextureWithDescriptor:tex];
        if (!t)
            fail(@"Cannot allocate frame");
        return t;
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
        field = volume(MTLPixelFormatRG16Float);
        shadow = volume(MTLPixelFormatR16Float);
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
        auto enc = [buffer computeCommandEncoder];
        [enc setBytes:&frame length:sizeof(frame) atIndex:0];
        [enc setBytes:&lobes length:sizeof(lobes) atIndex:1];
        [enc setTexture:randomMap atIndex:0];
        [enc setTexture:frame<0 ? cirrus : field atIndex:1];
        [enc setTexture:frame<0 ? cirrusLight : shadow atIndex:2];
        [enc setTexture:cells atIndex:4];
        [enc setComputePipelineState:density];
        [enc dispatchThreads:MTLSizeMake(nx, ny, nz) threadsPerThreadgroup:MTLSizeMake(8, 8, 2)];
        [enc setComputePipelineState:light];
        [enc dispatchThreads:MTLSizeMake(nx, ny, nz) threadsPerThreadgroup:MTLSizeMake(8, 8, 2)];
        [enc endEncoding];
    }
    void probe(id<MTLCommandBuffer> buffer, const Cue &c) {
        auto enc=[buffer computeCommandEncoder];
        [enc setComputePipelineState:reflectScene];
        [enc setBytes:&c length:sizeof(c) atIndex:0];
        tower.bind(enc);
        [enc setTexture:terrain atIndex:0];
        [enc setTexture:environment atIndex:1];
        [enc setTexture:field atIndex:2];
        [enc setTexture:shadow atIndex:3];
        [enc setTexture:cells atIndex:4];
        [enc setTexture:cirrus atIndex:5];
        [enc setTexture:cirrusLight atIndex:6];
        [enc dispatchThreads:MTLSizeMake(probeW,probeH,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
        [enc endEncoding];
        auto blit=[buffer blitCommandEncoder];
        [blit generateMipmapsForTexture:environment];
        [blit endEncoding];
    }
    Film(int w, string data, string src) : width(w), height(w * 16 / 9) {
        device = MTLCreateSystemDefaultDevice();
        if (!device || ![device supportsTextureSampleCount:samples])
            fail(@"Metal MSAA unavailable");
        fprintf(stderr, "%s\n", device.name.UTF8String);
        queue = [device newCommandQueue];
        NSError *err = nil;
        NSString *code = [NSString stringWithContentsOfFile:@(src.c_str())
                                                   encoding:NSUTF8StringEncoding
                                                      error:&err];
        if (!code)
            fail(err.localizedDescription);
        shaders = [device newLibraryWithSource:code options:nil error:&err];
        if (!shaders)
            fail(err.localizedDescription);
        if (err)
            fprintf(stderr, "%s\n", err.localizedDescription.UTF8String);
        auto pipeline = [MTLRenderPipelineDescriptor new];
        pipeline.rasterSampleCount = samples;
        pipeline.colorAttachments[0].pixelFormat = fp;
        pipeline.depthAttachmentPixelFormat = depth;
        pipeline.vertexFunction = [shaders newFunctionWithName:@"project"];
        pipeline.fragmentFunction = [shaders newFunctionWithName:@"surface"];
        draw = [device newRenderPipelineStateWithDescriptor:pipeline error:&err];
        if (!draw)
            fail(err.localizedDescription);
        auto dd = [MTLDepthStencilDescriptor new];
        dd.depthCompareFunction = MTLCompareFunctionLess;
        dd.depthWriteEnabled = YES;
        zTest = [device newDepthStencilStateWithDescriptor:dd];
        z = image(depth, MTLTextureUsageRenderTarget, samples);
        color = image(fp, MTLTextureUsageRenderTarget, samples);
        atmospherics(data);
        result = image(MTLPixelFormatRGBA8Unorm, MTLTextureUsageShaderWrite, 1, true);
        auto sunlight = [MTLRenderPipelineDescriptor new];
        sunlight.depthAttachmentPixelFormat = depth;
        sunlight.vertexFunction = [shaders newFunctionWithName:@"sunProject"];
        sun = [device newRenderPipelineStateWithDescriptor:sunlight error:&err];
        if (!sun) fail(err.localizedDescription);
        auto target = MTLTextureUsageShaderRead | MTLTextureUsageRenderTarget;
        scene = image(fp, target);
        distance = image(depth, target);
        auto desc = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:depth
                       width:mapSize height:mapSize mipmapped:NO];
        desc.storageMode = MTLStorageModePrivate;
        desc.usage = target;
        map = [device newTextureWithDescriptor:desc];
        composite = kernel(@"compose");
        optics = kernel(@"lens");
        reflectScene = kernel(@"reflectScene");
        auto dome=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:fp width:probeW height:probeH mipmapped:YES];
        dome.storageMode=MTLStorageModePrivate;
        dome.usage=MTLTextureUsageShaderWrite|MTLTextureUsageShaderRead;
        environment=[device newTextureWithDescriptor:dome];

        negative = image(fp, MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite);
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
        int idx = 0;
        for (const auto &name : {"ground", "left", "right", "booster", "terrain", "bank", "farStack", "farShip", "farB23", "stack", "ship"})
        {
            models[idx].read(device, data + "/" + name + ".mesh",idx<4 || idx>=9);
            idx++;
        }
        tower.build(device,queue,models);
        ifstream in(data + "/cues.bin", ios::binary);
        if (!in.read(reinterpret_cast<char *>(cues.data()), sizeof(cues[0])*cues.size()))
            fail(@"Missing cues");
    }
    void raster(id<MTLCommandBuffer> buffer, const Cue &c, bool isSun) {
        auto pass = [MTLRenderPassDescriptor renderPassDescriptor];
        if (!isSun) {
            auto dst = pass.colorAttachments[0];
            dst.texture = color;
            dst.resolveTexture = scene;
            dst.loadAction = MTLLoadActionClear;
            dst.storeAction = MTLStoreActionMultisampleResolve;
            dst.clearColor = MTLClearColorMake(0, 0, 0, 0);
            pass.depthAttachment.resolveTexture = distance;
            pass.depthAttachment.depthResolveFilter = MTLMultisampleDepthResolveFilterSample0;
        }
        pass.depthAttachment.texture = isSun ? map : z;
        pass.depthAttachment.loadAction = MTLLoadActionClear;
        pass.depthAttachment.storeAction = isSun ? MTLStoreActionStore : MTLStoreActionMultisampleResolve;
        pass.depthAttachment.clearDepth = 1;
        auto enc = [buffer renderCommandEncoderWithDescriptor:pass];
        [enc setRenderPipelineState:isSun ? sun : draw];
        [enc setDepthStencilState:zTest];
        [enc setVertexBytes:&c length:sizeof(c) atIndex:1];
        if (!isSun) {
            [enc setFragmentBytes:&c length:sizeof(c) atIndex:1];
            [enc setFragmentTexture:map atIndex:0];
            [enc setFragmentTexture:terrain atIndex:1];
            [enc setFragmentTexture:environment atIndex:2];
        }
        const int count=int(c.data[19]);
        for (int idx=-5;idx<count;idx++) {
            int kind=idx;
            if (idx<0) {
                kind = idx==-5 ? 5 : idx==-4 ? 4 : idx+3;
                if(kind==5 && c.data[7]>155)continue;
                if(kind==4 && c.data[14]>.86f)continue;
            } else {
                auto s = c.data+20+idx*20;
                int type=int(s[11]);
                float distanceToEye=s[19];
                kind=idx+6;
                if(isSun && distanceToEye>350.f)continue;
                if(!isSun) {
                    const float x=s[16]-c.data[0], y=s[17]-c.data[1], z=s[18]-c.data[2];
                    const auto proj=[&](int j){return c.data[j]*x+c.data[j+1]*y+c.data[j+2]*z;};
                    float f=proj(12),tan=c.data[3],r=s[3]*(type==1?67.f:type==2?32.f:42.f);
                    if(f < -r || abs(proj(4)-f*c.data[15]) > .5625f*tan*f+1.3f*r ||
                       abs(proj(8)-f*c.data[11]) > tan*f+2.f*r)continue;
                }
                int model=5+type;
                if (distanceToEye < 130.f*s[3]+55.f)
                    model=type==1 ? 9 : type==2 ? 10 : 3;
                // Draw the full meshes when near. All levels share nozzle planes.
                const auto &mesh=models.at(model);
                [enc setVertexBuffer:mesh.v offset:0 atIndex:0];
                if(!isSun)[enc setVertexBuffer:mesh.surface offset:0 atIndex:3];
                [enc setVertexBytes:&kind length:sizeof(kind) atIndex:2];
                [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:mesh.count
                                  indexType:MTLIndexTypeUInt32 indexBuffer:mesh.i indexBufferOffset:0];
                continue;
            }
            const auto &mesh = models.at(kind);
            [enc setVertexBuffer:mesh.v offset:0 atIndex:0];
            if(!isSun)[enc setVertexBuffer:mesh.surface offset:0 atIndex:3];
            [enc setVertexBytes:&kind length:sizeof(kind) atIndex:2];
            [enc drawIndexedPrimitives:MTLPrimitiveTypeTriangle indexCount:mesh.count
                             indexType:MTLIndexTypeUInt32 indexBuffer:mesh.i indexBufferOffset:0];
        }
        [enc endEncoding];
    }
    void render(int index, unsigned char *bytes, int n) {
        auto buffer = [queue commandBuffer];
        auto &frame = cues.at(index);
        MTLSize size=MTLSizeMake(width,height,1), group=MTLSizeMake(16,8,1);
        {
            smoke(buffer,index);
            probe(buffer,frame[subframes/2]);
            raster(buffer,frame[subframes/2],true);
            for (int j=0;j<n;j++) {
                const Cue &c=frame[n==1?subframes/2:j];
                raster(buffer,c,false);
                auto enc=[buffer computeCommandEncoder];
                [enc setComputePipelineState:composite];
                [enc setBytes:&c length:sizeof(c) atIndex:0];
                [enc setBytes:&j length:sizeof(j) atIndex:1];
                [enc setTexture:scene atIndex:0];
                [enc setTexture:distance atIndex:1];
                [enc setTexture:field atIndex:2];
                [enc setTexture:shadow atIndex:3];
                [enc setTexture:negative atIndex:4];
                [enc setTexture:cells atIndex:5];
                [enc setTexture:cirrus atIndex:6];
                [enc setTexture:cirrusLight atIndex:7];
                [enc dispatchThreads:size threadsPerThreadgroup:group];
                [enc endEncoding];
            }
        }
        auto enc=[buffer computeCommandEncoder];
        [enc setComputePipelineState:optics];
        [enc setBytes:&frame[subframes/2] length:sizeof(Cue) atIndex:0];
        [enc setBytes:&index length:sizeof(index) atIndex:1];
        [enc setTexture:negative atIndex:0];
        [enc setTexture:result atIndex:1];
        [enc dispatchThreads:size threadsPerThreadgroup:group];
        [enc endEncoding];
        read(buffer,bytes);
    }
    void read(id<MTLCommandBuffer> buffer, unsigned char *bytes) {
        [buffer commit];
        [buffer waitUntilCompleted];
        if (buffer.status != MTLCommandBufferStatusCompleted)
            fail(buffer.error.localizedDescription);
        [result getBytes:bytes
             bytesPerRow:4 * width
              fromRegion:MTLRegionMake2D(0, 0, width, height)
             mipmapLevel:0];
    }
};
int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc != 7 && argc != 8) {
            fprintf(stderr, "Usage: render width first count step mesh-dir shader.metal [optional comma-separated frames]\n");
            return 2;
        }
        try {
            int width = stoi(argv[1]), first = stoi(argv[2]), count = stoi(argv[3]), step = stoi(argv[4]);
            vector<int> selection;
            if(argc==8) {
                istringstream list(argv[7]);
                string token;
                while(getline(list,token,',')) selection.push_back(stoi(token));
                if(int(selection.size())!=count)throw runtime_error("Invalid selection");
            }
            if (width < 144 || width > 2160 || width % 9 || first < 0 || first + (count-1)*step >= 2760 || count < 1 ||
                step < 1)
                throw runtime_error("Invalid frame range or width");
            auto start = chrono::steady_clock::now();
            Film film(width, argv[5], argv[6]);
            vector<unsigned char> data(film.width * film.height * 4);
            for (int k = 0; k < count; k++)
                @autoreleasepool {
                    int f = selection.empty() ? first + k * step : selection[k];
                    film.render(f, data.data(), subframes);
                    if (fwrite(data.data(), 1, data.size(), stdout) != data.size())
                        return 1;
                    if (k < 3 || k % 30 == 29 || k + 1 == count)
                        fprintf(stderr, "%d/%d (f%d)  %.3fs\n", k + 1, count, f,
                                chrono::duration<double>(chrono::steady_clock::now() - start).count());
                }
            return 0;
        } catch (const exception &e) {
            fprintf(stderr, "%s\n", e.what());
            return 1;
        }
    }
}
