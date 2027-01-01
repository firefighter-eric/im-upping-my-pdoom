// Native capability and geometry smoke test. No project source media required.
#import <Foundation/Foundation.h>
#import "../assets/MetalHistory.h"
#include <cstdio>
#import "check-exposures.h"

static id<MTLAccelerationStructure> build(id<MTLDevice> dev, id<MTLCommandBuffer> cmd,
                                         MTLAccelerationStructureDescriptor *desc) {
    auto size = [dev accelerationStructureSizesWithDescriptor:desc];
    auto tree = [dev newAccelerationStructureWithSize:size.accelerationStructureSize];
    auto scratch = [dev newBufferWithLength:size.buildScratchBufferSize options:MTLResourceStorageModePrivate];
    if (!tree || !scratch) throw std::runtime_error("Acceleration structure allocation failed");
    auto enc = [cmd accelerationStructureCommandEncoder];
    [enc buildAccelerationStructure:tree descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];
    [enc endEncoding];
    return tree;
}

static void check(id<MTLDevice> d, NSString *dir, bool &rays, bool &cone, bool &shutters) {
    NSError *error = nil;
    NSMutableString *source = [NSMutableString new];
    for (NSString *name in @[@"../assets/MetalVisibility.metal", @"../assets/MetalGuides.metal", @"../assets/MetalShutter.metal", @"../assets/MetalExposure.metal", @"check-rays.metal"]) {
        auto path = [dir stringByAppendingPathComponent:name];
        auto part = [NSString stringWithContentsOfFile:path encoding:NSUTF8StringEncoding error:&error];
        if (!part) throw std::runtime_error(error.localizedDescription.UTF8String);
        [source appendFormat:@"%@\n",part];
    }
    id<MTLLibrary> lib = [d newLibraryWithSource:source options:nil error:&error];
    if (!lib) throw std::runtime_error(error.localizedDescription.UTF8String);
    auto pipe = [d newComputePipelineStateWithFunction:[lib newFunctionWithName:@"checkRays"] error:&error];
    if (!pipe) throw std::runtime_error(error.localizedDescription.UTF8String);
    auto queue = [d newCommandQueue];
    auto cmd = [queue commandBuffer];
    const float vertices[] = {-1,-1,0, 1,-1,0, 0,1,0};
    auto g = [MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
    g.vertexBuffer = [d newBufferWithBytes:vertices length:sizeof(vertices) options:MTLResourceStorageModeShared];
    g.vertexStride = 3*sizeof(float); g.vertexFormat = MTLAttributeFormatFloat3;
    g.triangleCount = 1; g.opaque = YES;
    auto b = [MTLPrimitiveAccelerationStructureDescriptor descriptor];
    b.geometryDescriptors = @[g];
    auto child = build(d,cmd,b);
    MTLAccelerationStructureInstanceDescriptor rec{};
    rec.options = MTLAccelerationStructureInstanceOptionDisableTriangleCulling;
    rec.mask = 1;
    for (int i=0;i<3;i++) rec.transformationMatrix.columns[i].elements[i] = 1;
    rec.transformationMatrix.columns[3].elements[2] = 2;
    auto t = [MTLInstanceAccelerationStructureDescriptor descriptor];
    t.instancedAccelerationStructures = @[child]; t.instanceCount = 1;
    t.instanceDescriptorBuffer = [d newBufferWithBytes:&rec length:sizeof(rec) options:MTLResourceStorageModeShared];
    auto top = build(d,cmd,t);
    auto answer = [d newBufferWithLength:2*sizeof(uint32_t) options:MTLResourceStorageModeShared];
    auto e = [cmd computeCommandEncoder];
    [e setComputePipelineState:pipe];
    [e useResource:child usage:MTLResourceUsageRead];
    [e setAccelerationStructure:top atBufferIndex:0];
    [e setBuffer:answer offset:0 atIndex:1];
    [e dispatchThreadgroups:MTLSizeMake(1,1,1) threadsPerThreadgroup:MTLSizeMake(1,1,1)];
    [e endEncoding]; [cmd commit]; [cmd waitUntilCompleted];
    if (cmd.error) throw std::runtime_error(cmd.error.localizedDescription.UTF8String);
    auto result = static_cast<uint32_t *>(answer.contents);
    rays = result[0]==1; cone = result[1]==1;
    shutters=checkExposures(d,lib,queue);
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc!=2) {fprintf(stderr,"Use probe.sh\n");return 2;}
        auto d = MTLCreateSystemDefaultDevice();
        if (!d) {fprintf(stderr,"No Metal device\n");return 1;}
        bool fx = hybrid::History::supported(d), ok = false, rays = false, cone = false, shutters = false;
        try {
            if (d.supportsRaytracing) check(d,[NSString stringWithUTF8String:argv[1]],rays,cone,shutters);
            if (fx) {
                hybrid::History h;
                h.prepare(d,1280,720);
                ok = h.discontinuity(0,0) && h.fx.outputTexture.width==1280 && h.fx.outputTexture.height==720;
                h.lastCut = 1; h.lastFrame = 31; h.initialized = true;
                ok = ok && !h.discontinuity(32,1) && h.discontinuity(32,2) && h.discontinuity(30,1) && h.discontinuity(33,1);
                h.invalidate();
                ok = ok && h.discontinuity(32,1);
            }
        } catch(const std::exception &e) {
            fprintf(stderr,"%s\n",e.what());return 1;
        }
        NSDictionary *status = @{
            @"device":d.name, @"ray_tracing":@(d.supportsRaytracing),
            @"ray_tracing_from_render":@(d.supportsRaytracingFromRender),
            @"barycentrics":@(d.supportsShaderBarycentricCoordinates),
            @"tier2":@(d.argumentBuffersSupport==MTLArgumentBuffersTier2),
            @"fast_shutter_and_slow_integration":@(shutters),
            @"triangle_queries":@(rays), @"clipped_cones":@(cone),
            @"temporal_denoiser":@(fx), @"native_720p_and_reset_checks":@(ok)
        };
        NSData *json = [NSJSONSerialization dataWithJSONObject:status options:NSJSONWritingSortedKeys error:nil];
        fwrite(json.bytes,1,json.length,stdout); puts("");
        return ok && rays && cone && shutters ? 0 : 1;
    }
}
