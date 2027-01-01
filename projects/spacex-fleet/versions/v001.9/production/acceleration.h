// Each rigid bone references the original vertex stream. Mechanical cutaways
// share a deformation kernel with the vertex shader, including settling parts.
// Only the thin top-level instance list changes for rigid animation.
#include <cstring>
using AS=id<MTLAccelerationStructure>;
using Buffer=id<MTLBuffer>;
struct DrawPart{
 int bone;
 AS tree;
 Buffer positions,triangles;
 unsigned count;
};
struct Flex{
 DrawPart part;
 MTLPrimitiveAccelerationStructureDescriptor *desc;
 Buffer scratch;
 F spread{},axis{};
 M poses[96]{};
 float builtAt=0;
};
struct SurfaceAddress{
 uint64_t points,triangles;
 M normalTransform;
};
static_assert(sizeof(SurfaceAddress)==80);
static std::map<string,vector<DrawPart>> rigid;
static std::map<string,Flex> flex;
static unsigned long long fixedBuilds=0,flexBuilds=0,refits=0,trees=0;
static Buffer privateStore(NSUInteger size){
 auto data=[device newBufferWithLength:max(NSUInteger(16),size) options:MTLResourceStorageModePrivate];if(!data)abort();
 return data;
}
static auto blasDescription(Buffer vertices,Buffer indices,unsigned count,bool moving){
 auto g=[MTLAccelerationStructureTriangleGeometryDescriptor descriptor];
 g.vertexBuffer=vertices;g.vertexStride=48;g.vertexFormat=MTLAttributeFormatFloat3;
 g.indexType=MTLIndexTypeUInt32;g.indexBuffer=indices;g.triangleCount=count/3;g.opaque=YES;
 auto b=[MTLPrimitiveAccelerationStructureDescriptor descriptor];b.geometryDescriptors=@[g];
 if(moving)b.usage=MTLAccelerationStructureUsageRefit;
 return b;
}
static vector<DrawPart>& articulated(id<MTLCommandBuffer> cmd,const string& name,Model& model){
 auto& parts=rigid[name];
 if(!parts.empty())return parts;
 // Collect by pose index. The GLB conversion checked each primitive's
 // articulation, so no triangle may straddle two entries of the palette.
 std::map<int,vector<uint32_t>> lists;
 auto v=static_cast<const F*>(model.vertices.contents);
 auto indices=static_cast<const uint32_t*>(model.indices.contents);
 for(unsigned i=0;i<model.count;i+=3){
  int id=int(v[indices[i]*3].w+.5f);
  if(id<0||id>=96||int(v[indices[i+1]*3].w+.5f)!=id||int(v[indices[i+2]*3].w+.5f)!=id)abort();
  auto& list=lists[id];list.insert(list.end(),indices+i,indices+i+3);
 }
 for(auto& [bone,list]:lists){
  auto ib=lists.size()==1?model.indices:[device newBufferWithBytes:list.data() length:list.size()*4 options:MTLResourceStorageModeShared];
  auto geom=blasDescription(model.vertices,ib,list.size(),false);
  auto size=[device accelerationStructureSizesWithDescriptor:geom];
  AS tree=[device newAccelerationStructureWithSize:size.accelerationStructureSize];
  if(!tree)abort();
  auto scratch=privateStore(size.buildScratchBufferSize);
  auto acc=[cmd accelerationStructureCommandEncoder];
  [acc buildAccelerationStructure:tree descriptor:geom scratchBuffer:scratch scratchBufferOffset:0];
  [acc endEncoding];
  parts.push_back({bone,tree,model.vertices,ib,unsigned(list.size())});
  fixedBuilds++;
 }
 return parts;
}
static DrawPart& exploded(id<MTLCommandBuffer> cmd,const Object& o,Model& model,int slot){
 auto& f=flex[o.key+"-"+std::to_string(slot)];
 // Refitting the original tightly packed hierarchy forever gives most
 // leaves overlapping bounds after an explosion. Rebuild when crossing
 // into a different deformation or when the spread has shifted enough.
 // At a mechanical hold only the camera moves. Reuse the exact same
 // vertices and BVH until the palette or a displacement parameter changes.
 bool fresh=!f.part.tree;
 if(!fresh&&!std::memcmp(&o.spread,&f.spread,sizeof(F))&&
    !std::memcmp(&o.axis,&f.axis,sizeof(F))&&
    !std::memcmp(o.poses,f.poses,sizeof f.poses))return f.part;
 bool build=fresh||o.axis.w!=f.axis.w||fabs(o.spread.x-f.builtAt)>.156f;
 if(build)f.builtAt=o.spread.x;
 f.spread=o.spread;f.axis=o.axis;
 std::memcpy(f.poses,o.poses,sizeof f.poses);
 if(fresh){
  auto points=privateStore(model.vertices.length);
  f.desc=blasDescription(points,model.indices,model.count,true);
  auto size=[device accelerationStructureSizesWithDescriptor:f.desc];
  f.part={0,[device newAccelerationStructureWithSize:size.accelerationStructureSize],points,model.indices,model.count};
  if(!f.part.tree)abort();
  f.scratch=privateStore(max(size.buildScratchBufferSize,size.refitScratchBufferSize));
 }
 auto k=[cmd computeCommandEncoder];[k setComputePipelineState:warpPipe];
 [k setBuffer:model.vertices offset:0 atIndex:0];[k setBuffer:f.part.positions offset:0 atIndex:1];
 [k setBuffer:[device newBufferWithBytes:o.poses length:sizeof o.poses options:MTLResourceStorageModeShared] offset:0 atIndex:2];
 [k setBuffer:model.parts offset:0 atIndex:3];[k setBytes:&o.spread length:sizeof(F)*2 atIndex:4];
 [k dispatchThreads:MTLSizeMake(model.vertices.length/48,1,1) threadsPerThreadgroup:MTLSizeMake(128,1,1)];[k endEncoding];
 auto acc=[cmd accelerationStructureCommandEncoder];
 if(build){
  [acc buildAccelerationStructure:f.part.tree descriptor:f.desc scratchBuffer:f.scratch scratchBufferOffset:0];
  flexBuilds++;
 }else{
  [acc refitAccelerationStructure:f.part.tree descriptor:f.desc destination:nil scratchBuffer:f.scratch scratchBufferOffset:0];
  refits++;
 }
 [acc endEncoding];
 return f.part;
}
struct TraceScene{
 AS top;Buffer table;
 vector<DrawPart> referenced;
 void bind(id<MTLRenderCommandEncoder> enc){
  [enc setFragmentAccelerationStructure:top atBufferIndex:2];
  [enc setFragmentBuffer:table offset:0 atIndex:3];
  for(auto& r:referenced){
   [enc useResource:r.tree usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
   [enc useResource:r.positions usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
   [enc useResource:r.triangles usage:MTLResourceUsageRead stages:MTLRenderStageFragment];
  }
 }
 void prepare(id<MTLCommandBuffer> cmd,const Shot& shot){
  vector<MTLAccelerationStructureInstanceDescriptor> records;
  vector<SurfaceAddress> surfaces;
  std::map<string,int> counter;
  auto children=[NSMutableArray new];
  auto instance=[&](DrawPart& part,const M& world){
   if(fabs(simd_determinant(world))<1.e-12f)return; // retracted or hidden stage
   MTLAccelerationStructureInstanceDescriptor desc{};
   desc.options=MTLAccelerationStructureInstanceOptionOpaque|MTLAccelerationStructureInstanceOptionDisableTriangleCulling;
   desc.mask=255;desc.accelerationStructureIndex=unsigned(children.count);
   for(int column=0;column<4;column++)for(int row=0;row<3;row++)
    desc.transformationMatrix.columns[column].elements[row]=world.columns[column][row];
   records.push_back(desc);surfaces.push_back({part.positions.gpuAddress,part.triangles.gpuAddress,simd_transpose(simd_inverse(world))});
   [children addObject:part.tree];referenced.push_back(part);
  };
  for(auto& o:shot.objects){
   auto& model=getModel(o.key);
   if(o.spread.x>0){
    if(!model.parts)abort();
    instance(exploded(cmd,o,model,counter[o.key]++),I);
   }else{
    auto& pieces=articulated(cmd,o.key,model);
    for(auto& part:pieces)instance(part,o.poses[part.bone]);
   }
  }
  if(records.empty())abort();
  table=[device newBufferWithBytes:surfaces.data() length:surfaces.size()*sizeof(SurfaceAddress) options:MTLResourceStorageModeShared];
  auto topDesc=[MTLInstanceAccelerationStructureDescriptor descriptor];
  topDesc.instancedAccelerationStructures=children;
  topDesc.instanceCount=records.size();
  topDesc.instanceDescriptorBuffer=[device newBufferWithBytes:records.data() length:records.size()*sizeof(records[0]) options:MTLResourceStorageModeShared];
  auto size=[device accelerationStructureSizesWithDescriptor:topDesc];
  top=[device newAccelerationStructureWithSize:size.accelerationStructureSize];
  if(!top||!table)abort();
  auto scratch=privateStore(size.buildScratchBufferSize);
  auto acc=[cmd accelerationStructureCommandEncoder];
  [acc buildAccelerationStructure:top descriptor:topDesc scratchBuffer:scratch scratchBufferOffset:0];
  [acc endEncoding];trees++;
 }
};
