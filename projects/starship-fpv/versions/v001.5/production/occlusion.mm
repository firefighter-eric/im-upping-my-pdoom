// clang++ -std=c++20 -O3 -fobjc-arc -framework Foundation -framework Metal occlusion.mm -o occlusion
// occlusion DIRECTORY [ground left right booster ship stack]
// Each .ao stores one local visibility float per vertex, in the original vertex order.
#import <Foundation/Foundation.h>
#import <Metal/Metal.h>
#include <algorithm>
#include <array>
#include <chrono>
#include <cmath>
#include <cstdint>
#include <cstdio>
#include <fstream>
#include <stdexcept>
#include <string>
#include <vector>
using namespace std;

static const char *source=R"MSL(
#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;
using namespace metal::raytracing;
struct Vertex {packed_float3 position,normal,color; float metal,rough;};
struct Options {float radius; uint vehicle;};

kernel void bake(const device Vertex *mesh [[buffer(0)]],
                 primitive_acceleration_structure geometry [[buffer(1)]],
                 device float *visibility [[buffer(2)]],
                 constant Options &opts [[buffer(3)]],
                 uint i [[thread_position_in_grid]]) {
    const float3 p=mesh[i].position;
    float3 n=mesh[i].normal;
    if(dot(n,n)<1e-5f){visibility[i]=1;return;}
    n=normalize(n);
    // Some patches of the 9 m steel shell have duplicate faces with
    // opposite normals. Sample the exterior on both copies. Do not flip
    // normals in engine bells, recessed areas or tangential fin surfaces.
    float radius=length(p.xy);
    bool shell=opts.vehicle && p.z>1.2f && abs(radius-4.5f)<.08f && abs(dot(p.xy,n.xy))>3.8f;
    if(shell && dot(p.xy,n.xy)<0)n=-n;
    // Smooth orthonormal frame (Frisvad with the south pole folded).
    float s=copysign(1.f,n.z), a=-1.f/(s+n.z), b=n.x*n.y*a;
    float3 x=float3(1.f+s*n.x*n.x*a,s*b,-s*n.x);
    float3 y=float3(b,s+n.y*n.y*a,-n.y);

    intersector<triangle_data> tracer;
    tracer.assume_geometry_type(geometry_type::triangle);
    tracer.force_opacity(forced_opacity::opaque);
    ray probe;
    probe.origin=p+.005f*n;
    // Resolve near-coincident plate layers at the outer envelope. Never
    // move the actual vertices, and keep the probes below pipes and fins.
    if(shell && radius<4.505f)probe.origin.xy=p.xy*(4.51f/radius);
    probe.min_distance=.002f;
    probe.max_distance=opts.radius;
    // Fixed Fibonacci disk with cosine-weighted lift; nearest opaque
    // triangle with a smooth finite falloff, in this mesh's local metres.
    constexpr uint samples=48;
    float open=0;
    // The camera shader orients two-sided geometry to the visible side.
    // For deeply blocked non-hull samples check the opposite hemisphere,
    // giving the stored normal priority on genuine concave surfaces.
    for(uint side=0;side<2;++side) {
        if(side){
            if(shell || open>=.72f)break;
            n=-n;
            probe.origin=p+.005f*n;
        }
        float occluded=0;
        for(uint j=0;j<samples;++j) {
            float u=(float(j)+.5f)/samples;
            float phi=2.39996323f*j;
            probe.direction=sqrt(u)*(cos(phi)*x+sin(phi)*y)+sqrt(1-u)*n;
            auto hit=tracer.intersect(probe,geometry);
            if(hit.type==intersection_type::triangle){
                float w=1.f-hit.distance/opts.radius;
                occluded+=w*w*(3.f-2.f*w);
            }
        }
        open=max(open,(side?.72f:1.f)*saturate(1.f-occluded/samples));
    }
    visibility[i]=open;
}
)MSL";
using Buffer=id<MTLBuffer>;
struct Options {float radius;uint32_t vehicle;};
static void check(bool ok, NSString *msg) {
    if(!ok)throw runtime_error(msg ? msg.UTF8String : "Metal error");
}

struct Bake {
    id<MTLDevice> device;
    id<MTLCommandQueue> queue;
    id<MTLComputePipelineState> pipeline;
    Bake(){
        device=MTLCreateSystemDefaultDevice();
        check(device && device.supportsRaytracing,@"Requires Metal ray tracing support");
        queue=[device newCommandQueue];
        check(queue!=nil,@"Could not create Metal command queue");
        NSError *err=nil;
        auto lib=[device newLibraryWithSource:[NSString stringWithUTF8String:source] options:nil error:&err];
        check(lib!=nil,err.localizedDescription);
        pipeline=[device newComputePipelineStateWithFunction:[lib newFunctionWithName:@"bake"] error:&err];
        check(pipeline!=nil,err.localizedDescription);
        fprintf(stderr,"AO · %s · 48 rays per vertex\n",device.name.UTF8String);
    }
    Buffer allocate(size_t length,MTLResourceOptions options=MTLResourceStorageModeShared){
        auto b=[device newBufferWithLength:length options:options];
        check(b!=nil,@"Could not allocate AO buffer");
        return b;
    }
    void run(const string &dir,const string &model) {
        const auto begin=chrono::steady_clock::now();
        string base=dir+"/"+model;
        ifstream in(base+".mesh",ios::binary|ios::ate);
        in.exceptions(ios::badbit|ios::failbit);
        auto bytes=in.tellg();
        in.seekg(0);
        uint32_t nv,ni;
        in.read(reinterpret_cast<char *>(&nv),4);
        in.read(reinterpret_cast<char *>(&ni),4);
        if(!nv||!ni||ni%3||nv>16000000||ni>45000000||bytes!=streamoff(8+44ull*nv+4ull*ni))
            throw runtime_error("Invalid mesh "+base);
        auto vertices=allocate(44ull*nv),indices=allocate(4ull*ni),out=allocate(4ull*nv);
        in.read(static_cast<char *>(vertices.contents),vertices.length);
        in.read(static_cast<char *>(indices.contents),indices.length);
        auto index=static_cast<uint32_t *>(indices.contents);
        if(*max_element(index,index+ni)>=nv)throw runtime_error("Index outside "+base);
        auto triangles=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
        triangles.vertexBuffer=vertices;
        triangles.vertexStride=44;
        triangles.indexBuffer=indices;
        triangles.indexType=MTLIndexTypeUInt32;
        triangles.triangleCount=ni/3;
        triangles.opaque=YES;
        auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];
        desc.geometryDescriptors=@[triangles];
        auto size=[device accelerationStructureSizesWithDescriptor:desc];
        auto scene=[device newAccelerationStructureWithSize:size.accelerationStructureSize];
        check(scene!=nil,@"Cannot allocate triangle acceleration structure");
        auto scratch=allocate(size.buildScratchBufferSize,MTLResourceStorageModePrivate);
        auto cmd=[queue commandBuffer];
        auto build=[cmd accelerationStructureCommandEncoder];
        [build buildAccelerationStructure:scene descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];
        [build endEncoding];
        const bool vehicle=model=="ship"||model=="booster"||model=="stack";
        Options params={vehicle?1.35f:2.f,uint32_t(vehicle)};
        auto compute=[cmd computeCommandEncoder];
        [compute setComputePipelineState:pipeline];
        [compute setBuffer:vertices offset:0 atIndex:0];
        [compute setAccelerationStructure:scene atBufferIndex:1];
        [compute setBuffer:out offset:0 atIndex:2];
        [compute setBytes:&params length:sizeof(params) atIndex:3];
        [compute dispatchThreads:MTLSizeMake(nv,1,1)
             threadsPerThreadgroup:MTLSizeMake(min<NSUInteger>(128,pipeline.maxTotalThreadsPerThreadgroup),1,1)];
        [compute endEncoding];
        [cmd commit];
        [cmd waitUntilCompleted];
        check(cmd.status==MTLCommandBufferStatusCompleted,cmd.error.localizedDescription);
        auto values=static_cast<const float *>(out.contents);
        double mean=0;
        for(uint32_t i=0;i<nv;i++){
            float x=values[i];
            if(!(x>=0 && x<=1))throw runtime_error("Invalid AO for "+model);
            mean+=x;
        }
        ofstream file(base+".ao",ios::binary);
        file.exceptions(ios::badbit|ios::failbit);
        file.write(static_cast<const char *>(out.contents),out.length);
        file.close();
        double elapsed=chrono::duration<double>(chrono::steady_clock::now()-begin).count();
        fprintf(stderr,"%-8s %u vertices, %u triangles, visibility %.4f, %.3fs\n",model.c_str(),nv,ni/3,mean/nv,elapsed);
    }
};
int main(int argc,char **argv) {
    @autoreleasepool {
        try{
            if(argc<2)throw runtime_error("Usage: occlusion DIRECTORY [ship ...]");
            const vector<string> all={"ground","left","right","booster","ship","stack"};
            const vector<string> models=argc>2?vector<string>(argv+2,argv+argc):all;
            Bake baker;
            for(const auto &model:models)@autoreleasepool {
                if(find(all.begin(),all.end(),model)==all.end())throw runtime_error("Unexpected mesh "+model);
                baker.run(argv[1],model);
            }
        }catch(const exception &e){fprintf(stderr,"AO: %s\n",e.what());return 1;}
    }
    return 0;
}
