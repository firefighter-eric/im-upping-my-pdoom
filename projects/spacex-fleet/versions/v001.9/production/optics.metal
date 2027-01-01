#include <metal_raytracing>
using namespace metal::raytracing;
struct InstanceMaterial {device const V *points;device const uint *indices;float4x4 normalTransform;};
kernel void warpVertices(device const V *v [[buffer(0)]],device V *output [[buffer(1)]],
 device const float4x4 *pose [[buffer(2)]],device const float4 *pieces [[buffer(3)]],
 constant Motion& m [[buffer(4)]],uint i [[thread_position_in_grid]]){
 V a=v[i];Point g=displaced(a,i,pieces,m);
 float4x4 transform=pose[int(a.p.w+.5)];
 a.p.xyz=(transform*float4(g.p,1)).xyz;
 a.n.xyz=mappedNormal(transform,g.n);
 output[i]=a;
}
constexpr sampler flowSample(coord::normalized,address::repeat,filter::linear);
float3 ortho(float3 n){return normalize(cross(abs(n.y)<.78?float3(0,1,0):float3(1,0,0),n));}
float3 unit(float3 p){return p*rsqrt(max(1.e-20,dot(p,p)));}
// A Cranley-Patterson rotation per sensor pixel, constant between frames.
// Across the shutter use a 16-point rank-1 lattice with a different phase for
// each light. This avoids temporally crawling contact shadows on still parts.
float2 disk(float2 seed){
 float a=seed.x*6.2831853;
 return float2(cos(a),sin(a))*sqrt(seed.y);
}
float3 jitter(float3 n,float2 uv,float slope){
 float3 t=ortho(n),b=cross(n,t);
 return unit(n+slope*(t*uv.x+b*uv.y));
}
bool blocked(instance_acceleration_structure scene,float3 p,float3 w,float e,float bound){
 if(bound<=e)return false;
 ray r;r.origin=p;r.direction=w;r.min_distance=e;r.max_distance=bound;
 intersector<triangle_data,instancing> test;
 test.assume_geometry_type(geometry_type::triangle);test.force_opacity(forced_opacity::opaque);
 test.accept_any_intersection(true);
 return test.intersect(r,scene,255).type==intersection_type::triangle;
}
// Closest hits use the same transformed, animated triangles as the raster
// pass. The table supplies the per-bone inverse transpose. Deformed normals
// are already in world space and arrive with an identity transform.
float3 skyReflection(float3 r,float rough,float sw,float style,float y);
struct RaySurface{float d;float3 n,base;float metal,rough;};
RaySurface closestLayer(instance_acceleration_structure scene,device const InstanceMaterial* table,
 float3 origin,float3 direction,float e,float bound){
 ray r;r.origin=origin;r.direction=direction;r.min_distance=e;r.max_distance=bound;
 intersector<triangle_data,instancing> test;
 test.assume_geometry_type(geometry_type::triangle);test.force_opacity(forced_opacity::opaque);
 auto hit=test.intersect(r,scene,255);
 if(hit.type!=intersection_type::triangle)return {bound,float3(0),float3(0),0.,1.};
 const device InstanceMaterial& q=table[hit.instance_id];
 uint i=3*hit.primitive_id;
 V a=q.points[q.indices[i]],b=q.points[q.indices[i+1]],c=q.points[q.indices[i+2]];
 float2 uv=hit.triangle_barycentric_coord;
 float3 n=a.n.xyz*(1.-uv.x-uv.y)+b.n.xyz*uv.x+c.n.xyz*uv.y;
 n=unit((q.normalTransform*float4(n,0)).xyz);
 if(dot(n,direction)>0.)n=-n;
 int tag=int(a.col.w*.5);
 float rough=clamp(a.col.w-2*tag,.075,.92);
 float3 base=max(.004,a.col.rgb);
 float metal=saturate(a.n.w);
 if(tag==6){base=mix(base,float3(.23,.217,.196),.72);metal=.87;rough=.3;}
 if(tag==1||tag==15||tag==17){metal=.02;rough=.76;}
 if(tag==4||tag==20){rough=.09;metal=tag==4?.31:.88;}
 if(tag==7||tag==18){base*=float3(1.07,.85,.62);metal=.84;}
 return {hit.distance,n,base,metal,rough};
}
float3 incidentDome(constant Lens& l,float3 direction,float rough){
 float3 uvw=float3(dot(l.ax.xyz,direction),dot(l.ay.xyz,direction),-dot(l.az.xyz,direction));
 return skyReflection(uvw,rough,l.info.y,l.info.z,0.);
}
// Radiance that returns from another piece of hardware. Keep direct key
// visibility independent of environment occlusion, including in reflections.
float3 returnLight(RaySurface surface,float3 incoming,float3 key,float3 up,float visible){
 float3 N=surface.n,colour=surface.base;
 float3 light=mix(float3(.88,.75,.65),float3(.69,.823,.985),saturate(.5+.5*dot(N,up)));
 float cosNL=saturate(dot(N,key));
 float3 F0=mix(float3(.042),colour,surface.metal);
 float shine=pow(saturate(dot(reflect(incoming,N),key)),mix(80.,8.,surface.rough));
 float3 response=colour*(1.-.83*surface.metal)*(.126*light+float3(1.,.915,.83)*.84*cosNL*visible);
 response+=F0*(.082*light+cosNL*(.16+2.21*shine)*visible);
 return max(0.,response);
}
struct Transport{float key,rim,access;float3 ambient,reflection;float hit;};
Transport transport(instance_acceleration_structure scene,device const InstanceMaterial* table,
 constant Lens& l,float3 start,float3 N,float3 R,float3 key,float3 rim,float3 env,
 float eps,float rough,float metal,float3 tangent,float aniso,float2 rnd){
#if LIGHTING_CONTROL
 // Diagnostic control, never enabled for the complete film.
 return {1.,1.,1.,float3(0.),env,60000.};
#endif
 bool live=l.trace.z<0.,detail=l.trace.z>.5;
 float3 up=l.ay.xyz;
 float far=clamp(3.6*l.eye.w,27.,350.);
 float cap=clamp(.182*l.eye.w,.1,3.8);
 float3 sun=jitter(key,disk(rnd),l.info.z==2.?.015:.128);
 float3 side=jitter(rim,disk(fract(rnd.yx+float2(.24,.43))),.119);
 float keyOpen=dot(sun,N)>-.08&&!blocked(scene,start,sun,eps,far)?1.:0.;
 float rimOpen=dot(side,N)>-.08&&(live||!blocked(scene,start,side,eps,far))?1.:0.;
 float3 t=ortho(N),b=cross(N,t);
 float access=0.;float3 indirect=0.;
 int aoCount=live?1:detail?2:3;
 for(int i=0;i<aoCount;i++){
  // Rotate one stratified cosine sample per sector. Integrate the first
  // moment of incident colour instead of applying a black AO multiplier.
  float2 uv=fract(rnd+float2(.295,.167)+float2(.381966,.333333)*i);
  float2 u=disk(uv);
  float3 dir=t*u.x+b*u.y+N*sqrt(saturate(1.-dot(u,u)));
  RaySurface a=closestLayer(scene,table,start,dir,eps,cap);
  float weight=1.-smoothstep(.0,cap,a.d);
  access+=1.-weight;
  if(weight>.0005){
   float3 hit=start+dir*a.d+a.n*eps*1.45;
   float visible=(i==0&&!live&&dot(a.n,sun)>0.)?(blocked(scene,hit,sun,eps,far)?0.:1.):.46;
   indirect+=weight*returnLight(a,dir,sun,up,visible);
  }
 }
 access/=aoCount;indirect/=aoCount;
 float3 glossy=env;float hit=60000.;
 if(rough<.67||metal>.38){
  float2 ds=disk(fract(rnd.yx+float2(.77,.57)));
  // Broaden the reflected footprint across lathe marks rather than
  // convolving the image. The anisotropy follows the transformed shaft.
  float3 T=tangent-R*dot(tangent,R);
  T=dot(T,T)>.0001?unit(T):ortho(R);
  float3 B=cross(R,T);
  float slope=max(.001,rough*rough*.86);
  float3 D=unit(R+slope*(T*ds.x*(1.-.63*aniso)+B*ds.y*(1.+1.14*aniso)));
  if(dot(D,N)>.0){
   RaySurface a=closestLayer(scene,table,start,D,eps,far);
   if(a.d<far){
    hit=a.d;
    float3 p=start+D*a.d+a.n*(eps*1.4);
    float visible=dot(a.n,sun)>.0&&(live||!blocked(scene,p,sun,eps,far))?1.:0.;
    float3 light=returnLight(a,D,sun,up,visible);
    if(!live&&!detail&&(a.metal>.34||a.rough<.38)){
     float2 spread=disk(fract(rnd+float2(.127,.63)));
     float3 second=jitter(reflect(D,a.n),spread,.8*sq(a.rough));
     if(dot(second,a.n)>.0){
      RaySurface other=closestLayer(scene,table,p,second,eps,far);
      float3 source;
      if(other.d<far){
       float3 end=p+other.d*second+other.n*(eps*1.52);
       float open=dot(other.n,sun)>0.&&!blocked(scene,end,sun,eps,far)?1.:0.;
       source=returnLight(other,second,sun,up,open);
      }else{
       source=incidentDome(l,second,sqrt(sq(a.rough)+sq(rough)));
      }
      float3 F0=mix(float3(.041),a.base,a.metal);
      float3 Fr=F0+(1.-F0)*pow(saturate(1.+dot(D,a.n)),5.);
      light+=min(source,3.5)*Fr*(1.-.65*a.rough)*.86;
     }
    }
    glossy=mix(env,light,.97-.179*rough);
   }
  }
 }
 return {keyOpen,rimOpen,access,indirect,glossy,hit};
}
// Finite emitters on the two nearest active plumes. Stagger the two
// distances on the primary flame and the one on the neighbouring flame.
// Trace toward the sampled point only, not through the far end of the jet.
float3 plumeLighting(instance_acceleration_structure scene,constant Lens& l,constant Jet* jets,
 float3 P,float3 start,float3 N,float3 R,float3 F,float3 base,float metal,float rough,float eps,float2 rnd){
 if(l.trace.y<.5||LIGHTING_CONTROL)return 0.;
 float best=1.e8,next=1.e8;int primary=-1,neighbour=-1;
 for(int i=0;i<int(l.trace.y);i++){
  Jet j=jets[i];if(j.a.w>1.5||j.a.x<.0001)continue;
  float3 v=j.tip.xyz-j.base.xyz;
  float3 d=P-j.base.xyz;
  float3 h=d-v*saturate(dot(d,v)/max(dot(v,v),.0001));
  float d2=dot(h,h)/sq(j.base.w);
  if(d2<best){next=best;neighbour=primary;best=d2;primary=i;}
  else if(d2<next){next=d2;neighbour=i;}
 }
 if(best>225.||primary<0)return 0.;
 float3 color=0.;
 int count=l.trace.z<0.?1:((neighbour>=0&&next<103.)?3:2);
 for(int i=0;i<count;i++){
  Jet j=jets[i<2?primary:neighbour];
  float3 axis=unit(j.tip.xyz-j.base.xyz);
  float radius=j.base.w;
  float3 t=ortho(axis),b=cross(axis,t);
  float2 samplePt=disk(fract(rnd+float2(.61,.27)*i+.219));
  float z=fract(rnd.x*.457+rnd.y*.613+.38*i);
  float d=min(length(j.tip.xyz-j.base.xyz)*.925/radius,i==0?.206+.518*z:i==1?1.81+3.79*z:.639+1.99*z);
  float3 source=j.base.xyz+radius*(d*axis+(.666+.041*d)*(t*samplePt.x+b*samplePt.y));
  float3 delta=source-start;
  float dist=length(delta);float3 L=delta/max(dist,1.e-6);
  float wrap=max(0.,dot(N,L));
  if(wrap>.0001&&!blocked(scene,start,L,eps,dist-eps)){
   float shine=pow(saturate(dot(R,L)),mix(36.,3.,rough));
   float fall=(i==0?1.24:i==1?2.69:1.69)/(1.+sq(dist/radius)*.551);
   float3 response=base*wrap*(1.-.68*metal)+F*(.15*wrap+2.58*shine)+.063*wrap;
   float3 light=mix(float3(1.,.288,.051),float3(.213,.493,1.),j.a.y);
   color+=mix(light,float3(1.,.906,.802),.114/(1.+d))*response*fall*j.a.x;
  }
 }
 return color;
}
