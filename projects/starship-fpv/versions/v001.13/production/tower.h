#pragma once
// The three BLAS use the same closed-pose mesh buffers as the raster pass.
// Each arm moves rigidly; the probe traces in its local frame, so the BVHs
// stay resident without refitting across frames or shutter samples.
struct TowerAS {
    array<id<MTLAccelerationStructure>,3> blas{};
    array<Buffer,3> vertex{}, index{};

    void build(Device device,id<MTLCommandQueue> queue,const array<Mesh,11> &models) {
        if(!device.supportsRaytracing) throw runtime_error("Tower reflections need Metal ray tracing");
        for (NSUInteger k=0;k<3;++k) @autoreleasepool {
            const auto &mesh=models[k];
            if (!mesh.v || !mesh.i || !mesh.count || mesh.count%3)
                throw runtime_error("Missing tower mesh "+to_string(k));
            vertex[k]=mesh.v;
            index[k]=mesh.i;
            auto tri=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
            tri.vertexBuffer=mesh.v;
            tri.vertexStride=44;
            tri.indexBuffer=mesh.i;
            tri.indexType=MTLIndexTypeUInt32;
            tri.triangleCount=mesh.count/3;
            tri.opaque=YES;
            auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];
            desc.geometryDescriptors=@[tri];
            const auto sizes=[device accelerationStructureSizesWithDescriptor:desc];
            blas[k]=[device newAccelerationStructureWithSize:sizes.accelerationStructureSize];
            auto scratch=[device newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
            if(!blas[k] || !scratch) throw runtime_error("Cannot allocate tower BVH");
            auto cmd=[queue commandBuffer];
            auto enc=[cmd accelerationStructureCommandEncoder];
            [enc buildAccelerationStructure:blas[k] descriptor:desc scratchBuffer:scratch scratchBufferOffset:0];
            [enc endEncoding];
            [cmd commit];
            [cmd waitUntilCompleted];
            if(cmd.status!=MTLCommandBufferStatusCompleted)
                throw runtime_error(cmd.error.localizedDescription.UTF8String ?: "Tower BVH build failed");
        }
    }
    void bind(id<MTLComputeCommandEncoder> enc) const {
        for(NSUInteger k=0;k<3;++k){
            [enc setAccelerationStructure:blas[k] atBufferIndex:1+k];
            [enc setBuffer:vertex[k] offset:0 atIndex:4+2*k];
            [enc setBuffer:index[k] offset:0 atIndex:5+2*k];
        }
    }
};
