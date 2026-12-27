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
struct Film {
    Device device;
    id<MTLCommandQueue> queue;
    id<MTLLibrary> shaders;
    array<Mesh,11> models;
    Texture result, terrain, negative, direct, bounce, guide, tint, scratch, highlights;
    vector<array<Cue,subframes>> cues = vector<array<Cue,subframes>>(3474);
    Pipeline integrator, resolve, optics, highlightPass;
    SceneAS scene;
    int width, height;
    Texture image(MTLPixelFormat format, MTLTextureUsage usage, int aa = 1, bool cpu = false, bool pyramid = false) {
        auto tex = [MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format
                                                                      width:width
                                                                     height:height
                                                                  mipmapped:pyramid];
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
    Film(int w, string data, string src) : width(w), height(w * 16 / 9) {
        device = MTLCreateSystemDefaultDevice();
        if (!device || !device.supportsRaytracing)
            fail(@"Metal ray tracing unavailable");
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
        atmospherics(data);
        integrator = kernel(@"tracePaths");
        optics = kernel(@"lens");
        highlightPass = kernel(@"highlightPass");
        resolve = kernel(@"filterBounce");
        auto rw = MTLTextureUsageShaderRead | MTLTextureUsageShaderWrite;
        result = image(MTLPixelFormatRGBA8Unorm, MTLTextureUsageShaderWrite, 1, true);
        negative=image(fp,rw);
        highlights=image(fp,rw,1,false,true);
        direct=image(fp,rw);
        bounce=image(fp,rw);
        scratch=image(fp,rw);
        guide=image(fp,rw);
        tint=image(fp,rw);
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
            if(idx<=5 || idx>=9)models[idx].read(device, data + "/" + name + ".mesh",idx<4 || idx>=9);
            idx++;
        }
        scene.build(device,queue,models);
        ifstream in(data + "/cues.bin", ios::binary);
        if (!in.read(reinterpret_cast<char *>(cues.data()), sizeof(cues[0])*cues.size()))
            fail(@"Missing cues");
    }
    void render(int index, unsigned char *bytes, int n) {
        auto buffer = [queue commandBuffer];
        auto &frame = cues.at(index);
        MTLSize size=MTLSizeMake(width,height,1), group=MTLSizeMake(16,8,1);
        smoke(buffer,index);
        // Each shutter time has its own immutable set of transforms.
        for(int j=0;j<n;j++) {
            const Cue &c=frame[j];
            scene.update(buffer,c,j);
            auto enc=[buffer computeCommandEncoder];
            [enc setComputePipelineState:integrator];
            [enc setBytes:&c length:sizeof(c) atIndex:0];
            [enc setBytes:&j length:sizeof(j) atIndex:1];
            scene.bind(enc,j);
            [enc setTexture:terrain atIndex:0];
            [enc setTexture:field atIndex:1];
            [enc setTexture:shadow atIndex:2];
            [enc setTexture:cells atIndex:3];
            [enc setTexture:cirrus atIndex:4];
            [enc setTexture:cirrusLight atIndex:5];
            [enc setTexture:direct atIndex:6];
            [enc setTexture:bounce atIndex:7];
            [enc setTexture:guide atIndex:8];
            [enc setTexture:tint atIndex:9];
            [enc dispatchThreads:size threadsPerThreadgroup:MTLSizeMake(8,8,1)];
            [enc endEncoding];
        }
        for(int j=0;j<2;++j){
            auto enc=[buffer computeCommandEncoder];
            [enc setComputePipelineState:resolve];
            [enc setBytes:&j length:sizeof(j) atIndex:0];
            [enc setTexture:j?scratch:bounce atIndex:0];
            [enc setTexture:j?negative:scratch atIndex:1];
            [enc setTexture:direct atIndex:2];
            [enc setTexture:guide atIndex:3];
            [enc setTexture:tint atIndex:4];
            [enc dispatchThreads:size threadsPerThreadgroup:group];
            [enc endEncoding];
        }
        // Extract in scene-linear HDR, reduce AFTER applying the soft knee.
        auto extract=[buffer computeCommandEncoder];
        [extract setComputePipelineState:highlightPass];
        [extract setTexture:negative atIndex:0];
        [extract setTexture:highlights atIndex:1];
        [extract dispatchThreads:size threadsPerThreadgroup:group];
        [extract endEncoding];
        auto downsample=[buffer blitCommandEncoder];
        [downsample generateMipmapsForTexture:highlights];
        [downsample endEncoding];
        auto enc=[buffer computeCommandEncoder];
        [enc setComputePipelineState:optics];
        [enc setBytes:&frame[subframes/2] length:sizeof(Cue) atIndex:0];
        [enc setBytes:&index length:sizeof(index) atIndex:1];
        [enc setTexture:negative atIndex:0];
        [enc setTexture:result atIndex:1];
        [enc setTexture:highlights atIndex:2];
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
            if (width < 144 || width > 2160 || width % 9 || first < 0 || first + (count-1)*step >= 3474 || count < 1 ||
                step < 1)
                throw runtime_error("Invalid frame range or width");
            auto start = chrono::steady_clock::now();
            Film film(width, argv[5], argv[6]);
            vector<unsigned char> data(film.width * film.height * 4);
            for (int k = 0; k < count; k++)
                @autoreleasepool {
                    int f = selection.empty() ? first + k * step : selection[k];
                    if(f<0 || f>=3474)throw runtime_error("Outside source window");
                    film.render(f, data.data(), subframes);
                    if (fwrite(data.data(), 1, data.size(), stdout) != data.size())
                        return 1;
                    if (k < 3 || k % 15 == 14 || k + 1 == count)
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
