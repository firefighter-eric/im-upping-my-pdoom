#include <metal_raytracing>
using namespace metal::raytracing;
struct InstanceMaterial {device const V *points;device const uint *indices;float4x4 world;};
kernel void warpVertices(device const V *v [[buffer(0)]],device V *output [[buffer(1)]],
 device const float4x4 *pose [[buffer(2)]],device const float4 *pieces [[buffer(3)]],
 constant Motion& m [[buffer(4)]],uint i [[thread_position_in_grid]]){
 V a=v[i];Point g=displaced(a,i,pieces,m);
 float4x4 transform=pose[int(a.p.w+.5)];
 a.p.xyz=(transform*float4(g.p,1)).xyz;
 a.n.xyz=(transform*float4(g.n,0)).xyz;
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
struct Bounce{float d;float3 energy;};
// Trace one world-space bounce, including unseen sides of the same part and
// neighbouring instances. The hit material and barycentric normal supply
// reflected radiance. An open ray sees the studio or the sky.
Bounce traceSurface(instance_acceleration_structure scene,device const InstanceMaterial* table,
 float3 p,float3 w,float e,float bound,float3 sun,float3 sky){
 ray r;r.origin=p;r.direction=w;r.min_distance=e;r.max_distance=bound;
 intersector<triangle_data,instancing> test;
 test.assume_geometry_type(geometry_type::triangle);test.force_opacity(forced_opacity::opaque);
 auto hit=test.intersect(r,scene,255);
 if(hit.type!=intersection_type::triangle)return {bound,float3(0)};
 const device InstanceMaterial& q=table[hit.instance_id];
 uint i=hit.primitive_id*3;
 V a=q.points[q.indices[i]],b=q.points[q.indices[i+1]],c=q.points[q.indices[i+2]];
 float2 bc=hit.triangle_barycentric_coord;
 float3 n=a.n.xyz*(1.-bc.x-bc.y)+b.n.xyz*bc.x+c.n.xyz*bc.y;
 n=unit((q.world*float4(n,0)).xyz);
 if(dot(n,w)>0.)n=-n;
 float shine=pow(saturate(dot(reflect(w,n),sun)),14.);
 float3 base=max(.015,a.col.xyz);
 float3 fill=mix(float3(.94,.94,.94),float3(.64,.79,1.),.5+.5*dot(n,sky));
 float f=pow(1.-abs(dot(n,w)),4.);
 float3 reflected=base*fill*(.075+.52*saturate(dot(n,sun))+.121*saturate(dot(n,sky)))*(1.-.33*a.n.w);
 reflected+=mix(float3(.045),base,a.n.w)*(.073+1.42*shine)+f*.084;
 return {hit.distance,reflected};
}
struct Transport{float key,rim,access;float3 ambient,reflection;float hit;};
Transport transport(instance_acceleration_structure scene,device const InstanceMaterial* table,
 constant Lens& l,float3 start,float3 N,float3 R,float3 key,float3 rim,float3 env,
 float eps,float rough,float metal,float2 pixel,float2 rnd){
 float3 up=l.ay.xyz;
 float far=clamp(2.91*l.eye.w,19.,300.);
 float cap=clamp(.235*l.eye.w,.085,3.6);
 float3 sun=jitter(key,disk(rnd),l.info.z==2.?.019:.118);
 bool live=l.trace.z<0.;
 float3 side=jitter(rim,disk(fract(rnd.yx+float2(.23,.46))),.139);
 float keyOpen=dot(sun,N)>-.05&&!blocked(scene,start,sun,eps,far)?1.:0.;
 float rimOpen=dot(side,N)>-.04&&(live||!blocked(scene,start,side,eps,far))?1.:0.;
 float3 t=ortho(N),b=cross(N,t);
 float access=0.;float3 indirect=0.;
 for(int i=0;i<2;i++){
  if(i>0&&live){access*=2.;indirect*=2.;break;}
  float2 u=disk(fract(rnd+float2(.295,.167)+float2(.5,.5)*i));
  float3 dir=t*u.x+b*u.y+N*sqrt(saturate(1.-dot(u,u)));
  Bounce ao=traceSurface(scene,table,start,dir,eps,cap,key,up);
  float weight=1.-smoothstep(.0,cap,ao.d);
  access+=.5*(1.-weight);
  indirect+=.5*weight*ao.energy;
 }
 float3 glossy=env;float hit=60000.;
 if(rough<.64||metal>.43){
  float2 ds=disk(fract(rnd.yx+float2(.77,.57)));
  float3 direction=jitter(R,ds,max(.001,rough*rough*.77));
  if(dot(direction,N)>0.){
   Bounce r=traceSurface(scene,table,start,direction,eps,far,key,up);
   if(r.d<far)hit=r.d;
   if(r.d<far)glossy=mix(env,r.energy,.94-.28*rough);
  }
 }
 return {keyOpen,rimOpen,access,indirect,glossy,hit};
}
// A pair of samples of the closest jet supply the warm or blue bounce
// on the nozzle, the neighbouring ribs and the staging assembly. Evaluate
// a finite emitter so that a reflector looking along the jet sees a streak.
float3 plumeLighting(instance_acceleration_structure scene,constant Lens& l,constant Jet* jets,
 float3 P,float3 start,float3 N,float3 R,float3 F,float3 base,float metal,float rough,float eps,float2 rnd){
 if(l.trace.y<.5)return 0.;
 float best=1.e8;int chosen=0;
 for(int i=0;i<int(l.trace.y);i++){
  Jet j=jets[i];if(j.a.w>1.5)continue;
  float3 v=j.tip.xyz-j.base.xyz;
  float3 d=P-j.base.xyz;
  float3 h=d-v*saturate(dot(d,v)/max(dot(v,v),.0001));
  float d2=dot(h,h)/sq(j.base.w);
  if(d2<best){best=d2;chosen=i;}
 }
 if(best>225.)return 0.;
 Jet j=jets[chosen];float3 axis=unit(j.tip.xyz-j.base.xyz);
 float radius=j.base.w;
 float3 t=ortho(axis),b=cross(axis,t);
 float3 light=mix(float3(1.,.275,.048),float3(.25,.54,1.),j.a.y);
 float3 color=0.;
 for(int i=0;i<2;i++){
  if(i>0&&l.trace.z<0.)break;
  float2 samplePt=disk(fract(rnd+float2(.61,.27)*i+.219));
  float d=i==0?.31:3.9;
  float3 source=j.base.xyz+radius*(d*axis+(.68+.037*d)*(t*samplePt.x+b*samplePt.y));
  float3 delta=source-start;
  float dist=length(delta);float3 L=delta/max(dist,1.e-6);
  float wrap=max(0.,dot(N,L));
  if(wrap>.0001&&!blocked(scene,start,L,eps,dist-eps)){
   float shine=pow(saturate(dot(R,L)),mix(34.,3.,rough));
   float fall=(i==0?1.42:2.51)/(1.+sq(dist/radius)*.53);
   float3 response=base*wrap*(1.-.62*metal)+F*(.18*wrap+2.4*shine)+.066*wrap;
   color+=light*response*fall;
  }
 }
 return j.a.x*color;
}
