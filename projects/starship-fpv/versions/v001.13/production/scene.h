#pragma once
#include <cmath>
#include <cstdint>
#include <cstring>

// One BLAS per full-resolution model, one queue-ordered TLAS. The first seven
// instances are the site, followed by exactly the active vehicles in cue order.
struct SceneAS {
    using AS = id<MTLAccelerationStructure>;
    using Instance = MTLAccelerationStructureInstanceDescriptor;
    static constexpr size_t parts=8, slots=1, site=7, maxShips=39, capacity=site+maxShips;
    static constexpr array<int,parts> modelIds={0,1,2,4,5,9,10,3};
    // Negative kinds place the corresponding arm on the ship tower.
    static constexpr array<int,site> siteKinds={0,1,2,4,5,-1,-2};
    static constexpr array<uint32_t,site> siteMeshes={0,1,2,3,4,1,2};
    // Metal 3 tier-2 argument buffer. Pointers are GPU virtual addresses,
    // including the *original* 44-byte Vertex and uint32_t index arrays.
    struct MeshAddress {
        uint64_t vertex,index,finish;
        uint32_t kind,padding;
    };
    static_assert(sizeof(MeshAddress)==32);
    array<AS,parts> blas{};
    array<AS,slots> tlas{};
    array<Buffer,slots> scratch{}, instances{};
    array<MTLInstanceAccelerationStructureDescriptor *,slots> top{};
    array<Buffer,3*parts> geometry{};
    array<array<Instance,capacity>,slots> previous{};
    array<size_t,slots> previousCount{};
    Buffer table;

    static MTLPackedFloat4x3 transform(int kind,const Cue &c) {
        MTLPackedFloat4x3 m;
        auto &v=m.columns;
        v[0]={1,0,0}; v[1]={0,1,0}; v[2]={0,0,1}; v[3]={0,0,0};
        if(std::abs(kind)==1 || std::abs(kind)==2) {
            // Same arm pin and angle as world() in perspective.metal.
            float side=std::abs(kind)==1?-1.f:1.f;
            float a=side*.561f*c.data[kind<0?818:819], cs=std::cos(a), sn=std::sin(a);
            float x=side*7.94f, y=23.45f;
            v[0]={cs,sn,0}; v[1]={-sn,cs,0};
            float dx=kind<0?c.data[816]:0.f, dy=kind<0?c.data[817]:0.f;
            v[3]={dx+x-(cs*x-sn*y),dy+y-(sn*x+cs*y),0};
        } else if(kind==5) {
            constexpr float a=.75470958f,b=.65605903f;
            v[0]={a,-b,0}; v[1]={b,a,0}; v[3]={-784.f*b,-784.f*a,.83f};
        } else if(kind>=6) {
            const float *e=c.data+20+(kind-6)*20;
            float s=e[3],x=e[4],y=e[5],z=e[6],w=e[7];
            // Columns of R(q) * scale, with q stored in xyzw order.
            v[0]={s*(1-2*(y*y+z*z)),s*2*(x*y+w*z),s*2*(x*z-w*y)};
            v[1]={s*2*(x*y-w*z),s*(1-2*(x*x+z*z)),s*2*(y*z+w*x)};
            v[2]={s*2*(x*z+w*y),s*2*(y*z-w*x),s*(1-2*(x*x+y*y))};
            v[3]={e[0],e[1],e[2]};
        }
        return m;
    }

    void build(Device device,id<MTLCommandQueue> queue,const array<Mesh,11> &models) {
        if(!device.supportsRaytracing || device.argumentBuffersSupport!=MTLArgumentBuffersTier2)
            throw runtime_error("Scene needs Metal ray tracing and tier 2 argument buffers");
        auto children=[NSMutableArray<id<MTLAccelerationStructure>> arrayWithCapacity:parts];
        array<MeshAddress,parts> addresses{};
        // Serialize the large builds to keep the coastal mesh's scratch space
        // from overlapping that of the tower and all full-detail vehicles.
        for(size_t k=0;k<parts;k++) @autoreleasepool {
            const auto &m=models[modelIds[k]];
            if(!m.v || !m.i || !m.surface || !m.count || m.count%3 ||
               m.v.length%44 || m.i.length!=m.count*4ull || m.surface.length!=m.v.length/22)
                throw runtime_error("Bad scene mesh "+to_string(modelIds[k]));
            geometry[3*k]=m.v; geometry[3*k+1]=m.i; geometry[3*k+2]=m.surface;
            addresses[k]={m.v.gpuAddress,m.i.gpuAddress,m.surface.gpuAddress,
                          k<5?uint32_t(siteKinds[k]):0u,0};
            auto mesh=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
            mesh.vertexBuffer=m.v;
            mesh.vertexStride=44;
            mesh.indexBuffer=m.i;
            mesh.indexType=MTLIndexTypeUInt32;
            mesh.triangleCount=m.count/3;
            mesh.opaque=YES;
            auto desc=[MTLPrimitiveAccelerationStructureDescriptor descriptor];
            desc.geometryDescriptors=@[mesh];
            auto sizes=[device accelerationStructureSizesWithDescriptor:desc];
            blas[k]=[device newAccelerationStructureWithSize:sizes.accelerationStructureSize];
            auto temp=[device newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
            if(!blas[k] || !temp)throw runtime_error("BLAS allocation failed for model "+to_string(modelIds[k]));
            auto cmd=[queue commandBuffer];
            auto enc=[cmd accelerationStructureCommandEncoder];
            [enc buildAccelerationStructure:blas[k] descriptor:desc scratchBuffer:temp scratchBufferOffset:0];
            [enc endEncoding];
            [cmd commit];
            [cmd waitUntilCompleted];
            if(cmd.status!=MTLCommandBufferStatusCompleted)
                throw runtime_error(cmd.error.localizedDescription.UTF8String ?: "Scene BLAS build failed");
            [children addObject:blas[k]];
        }
        table=[device newBufferWithBytes:addresses.data() length:sizeof(addresses) options:MTLResourceStorageModeShared];
        if(!table)throw runtime_error("Scene table allocation failed");
        previousCount.fill(0);
        for(size_t j=0;j<slots;j++){
            instances[j]=[device newBufferWithLength:sizeof(Instance)*capacity options:MTLResourceStorageModePrivate];
            if(!instances[j])throw runtime_error("Scene instance allocation failed");
            auto desc=[MTLInstanceAccelerationStructureDescriptor descriptor];
            desc.instancedAccelerationStructures=children;
            desc.instanceDescriptorBuffer=instances[j];
            desc.instanceDescriptorType=MTLAccelerationStructureInstanceDescriptorTypeDefault;
            desc.instanceDescriptorStride=sizeof(Instance);
            desc.instanceCount=capacity;
            top[j]=desc;
            const auto sizes=[device accelerationStructureSizesWithDescriptor:desc];
            tlas[j]=[device newAccelerationStructureWithSize:sizes.accelerationStructureSize];
            scratch[j]=[device newBufferWithLength:sizes.buildScratchBufferSize options:MTLResourceStorageModePrivate];
            if(!tlas[j] || !scratch[j])throw runtime_error("Scene TLAS allocation failed");
        }
    }

    void update(id<MTLCommandBuffer> buffer,const Cue &c,int j) {
        if(unsigned(j)>=slots)throw runtime_error("Invalid shutter slot");
        const float actors=c.data[19];
        if(!(actors>=0 && actors<=maxShips && std::floor(actors)==actors))
            throw runtime_error("Invalid active exposure count");
        const size_t count=site+size_t(actors), bytes=count*sizeof(Instance);
        array<Instance,capacity> rows{};
        for(size_t k=0;k<count;k++){
            uint32_t mesh;
            int kind;
            if(k<site){kind=siteKinds[k];mesh=siteMeshes[k];}
            else {
                const size_t actor=k-site;
                const float *e=c.data+20+actor*20;
                const float type=e[11];
                if(!(type==1 || type==2 || type==3) || !std::isfinite(e[3]) || e[3]<=0)
                    throw runtime_error("Invalid active vehicle "+to_string(actor));
                // The last cue slot is reserved for arm motion. Zero
                // engine intensity does not remove a docked vehicle.
                mesh=4u+uint32_t(type);
                kind=6+int(actor);
            }
            auto &r=rows[k];
            r.transformationMatrix=transform(kind,c);
            r.options=MTLAccelerationStructureInstanceOptionDisableTriangleCulling |
                      MTLAccelerationStructureInstanceOptionOpaque;
            // Only the opening exposures precede the subject. Both parked
            // vehicles are fully present for primary, bounce and shadow rays.
            // 1 = site and parked actors, 2 = opening ghosts, 4 = raster subject.
            // Shadow and reflection rays still see the subject in the TLAS.
            r.mask=k==site+size_t(c.data[18]) ? 4 :
                   (k>=site && k<site+size_t(c.data[18])) ? 2 : 1;
            // The near-bank patch is a small set built for the opening
            // tripod. It otherwise reads as a floating dark rectangle on
            // the water from above. Keep slot IDs stable for decodeHit().
            if(kind==5 && c.data[7]>=BANK_OUT)r.mask=0;
            r.intersectionFunctionTableOffset=0;
            r.accelerationStructureIndex=mesh;
        }
        // A stationary catch or a repeated shutter can reuse this slot's
        // hierarchy even if the camera, plume or lighting continued moving.
        if(previousCount[j]==count && !std::memcmp(previous[j].data(),rows.data(),bytes))return;
        // Never write a shared descriptor while a previous frame may be using
        // this shutter slot. The small immutable upload is retained by the
        // command buffer. GPU writes and reads are ordered on the render queue.
        auto upload=[buffer.device newBufferWithBytes:rows.data() length:bytes options:MTLResourceStorageModeShared];
        if(!upload)throw runtime_error("Scene transform upload failed");
        auto blit=[buffer blitCommandEncoder];
        [blit copyFromBuffer:upload sourceOffset:0 toBuffer:instances[j] destinationOffset:0 size:bytes];
        [blit endEncoding];
        top[j].instanceCount=count;
        auto enc=[buffer accelerationStructureCommandEncoder];
        [enc buildAccelerationStructure:tlas[j] descriptor:top[j] scratchBuffer:scratch[j] scratchBufferOffset:0];
        [enc endEncoding];
        previous[j]=rows;
        previousCount[j]=count;
    }
    void bind(id<MTLComputeCommandEncoder> enc,int j) const {
        if(unsigned(j)>=slots)throw runtime_error("Invalid shutter slot");
        [enc setAccelerationStructure:tlas[j] atBufferIndex:2];
        [enc setBuffer:table offset:0 atIndex:3];
        // All indirect resources must be declared resident, even when the
        // probe or shading path only uses a subset of the meshes.
        for(auto b:blas)[enc useResource:b usage:MTLResourceUsageRead];
        for(auto b:geometry)[enc useResource:b usage:MTLResourceUsageRead];
    }
};
