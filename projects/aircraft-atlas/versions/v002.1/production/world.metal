#include <metal_stdlib>
#include <metal_raytracing>
using namespace metal;
using namespace metal::raytracing;
struct Lens{
 float4x4 view,proj,stable,old;
 float4 eye,right,up,forward,sun,jit,timing,settings;
};
struct Vertex{float4 p,n,paint;};
struct Address {device const Vertex *verts;device const uint *indices;float4x4 normal;};
struct Out{float4 position [[position]];float3 point;float3 normal;float4 paint;float4 before;float3 local;float rough;};
struct G {half4 color [[color(0)]],normal [[color(1)]],paint [[color(2)]],motion [[color(3)]];};
float3 safe(float3 a){return a*rsqrt(max(1e-16f,dot(a,a)));}
float hash(float2 p){float3 c=fract(p.xyx*float3(.1031,.11369,.13787));c+=dot(c,c.yzx+19.19);return fract((c.x+c.y)*c.z);}
float n2(float2 p){
 float2 a=floor(p),b=fract(p);b=b*b*(3.-2.*b);
 return mix(mix(hash(a),hash(a+float2(1,0)),b.x),mix(hash(a+float2(0,1)),hash(a+1.),b.x),b.y);
}
float fb(float2 p){return n2(p)*.54+n2(p*2.13)*.26+n2(p*4.41)*.13+n2(p*9.05)*.07;}
constexpr sampler repeat3(coord::normalized,address::repeat,filter::linear);
float N(texture3d<half> tex,float3 p){return float(tex.sample(repeat3,p/128.,level(0)).r);}
float3 sky(float3 d,float3 sun){
 float h=pow(saturate(d.y+.025),.48);
 float3 c=mix(float3(.41,.65,1.02),float3(.017,.14,.38),saturate(1.76*h));
 float l=saturate(dot(d,sun));
 c+=float3(1.0,.94,.87)*(.18*pow(l,5.)+.48*pow(l,25.)+1.8*pow(l,280.)+7.*pow(l,1600.));
 return c;
}
float3 radiance(float3 p,float3 d,float3 sun,float rough,float ground){
 float3 c=sky(d,sun);
 float f=fb(d.xz*4.2+float2(p.x,p.z)*.014);
 float3 lower=mix(mix(float3(.19,.29,.41),float3(.89,.96,1.07),smoothstep(.15,.76,f)),float3(.19,.21,.23),ground);
 c=mix(lower,c,smoothstep(-.16,.065,d.y));
 float rim=pow(saturate(dot(d,normalize(float3(-.4,.58,-.8)))),80.);
 float glint=smoothstep(.96,1.,1.-abs(dot(d,float3(.03,.95,.2))-.14));
 return c+float3(.9,.97,1.)*(rim*2.2+glint*.45)*(1.-rough);
}
bool blocked(instance_acceleration_structure scene,float3 p,float3 d,float length){
 intersector<triangle_data,instancing> q;q.assume_geometry_type(geometry_type::triangle);
 q.force_opacity(forced_opacity::opaque);q.accept_any_intersection(true);
 ray r;r.origin=p;r.direction=d;r.min_distance=.0006;r.max_distance=length;
 return q.intersect(r,scene,255).type==intersection_type::triangle;
}
vertex Out airVertex(uint i [[vertex_id]],device const Vertex *vertices [[buffer(0)]],device const uint *links [[buffer(1)]],
 device const float4x4 *world [[buffer(2)]],device const float4x4 *prior [[buffer(3)]],constant Lens &c [[buffer(4)]]){
 Vertex v=vertices[i];uint k=links[uint(v.p.w+.5)];
 float4 p=world[k]*float4(v.p.xyz,1),cp=c.stable*p;
 cp.xy+=float2(2,-2)*c.jit.xy/c.jit.zw*cp.w;
 return {cp,p.xyz,(world[k]*float4(v.n.xyz,0)).xyz,v.paint,c.old*prior[k]*float4(v.p.xyz,1),v.p.xyz,v.n.w};
}
fragment G airSurface(Out a [[stage_in]],constant Lens& c [[buffer(0)]],instance_acceleration_structure scene [[buffer(2)]],
 device const Address* table [[buffer(3)]]){
 float3 p=a.point,n=safe(a.normal),v=safe(c.eye.xyz-p),l=c.sun.xyz;
 if(dot(v,n)<0.)n=-n;
 float z=dot(p-c.eye.xyz,c.forward.xyz),pix=z/(c.proj[0][0]*c.jit.z)*2.;
 float3 base=clamp(a.paint.rgb,0.,1.);float metal=a.paint.w;
 float grit=hash(floor(a.local.xy*270.+a.local.z*92.));
 float grain=(n2(a.local.xy*7.+a.local.z*17.)-.5)*.024+(.5-grit)*.065*(1.-smoothstep(.002,.012,pix));
 float rough=clamp(a.rough+grain,.09,.85);
 base*=1.+grain*.6;
 float3 origin=p+n*max(.00055f,min(pix*.11f,.006f));
 float nv=saturate(dot(n,v)),nl=saturate(dot(n,l));
 float3 h=safe(v+l);float nh=saturate(dot(n,h)),vh=saturate(dot(v,h));
 float a2=pow(rough,4.f),d=nh*nh*(a2-1.)+1.;
 float D=a2/(3.14159*d*d+.000003);
 float V=.5/max(.001f,nl*sqrt(nv*nv*(1.-a2)+a2)+nv*sqrt(nl*nl*(1.-a2)+a2));
 float3 f0=mix(float3(.041),base,metal),fres=f0+(1.-f0)*pow(1.-vh,5.);
 float3 reflectance=f0+(max(float3(1.-rough),f0)-f0)*pow(1.-nv,5.);
 float2 phase=fract(float2(hash(a.position.xy),hash(a.position.yx+48.5))+c.timing.x*30.*float2(.61803,.42857));
 float theta=phase.x*6.283185;
 float3 axis=safe(cross(n,abs(n.y)<.9?float3(0,1,0):float3(1,0,0)));
 float3 tang=axis*cos(theta)+cross(n,axis)*sin(theta);
 float vis=nl>0.&&blocked(scene,origin,safe(l+tang*.011*phase.y),260.)?0.:1.;
 float occ=blocked(scene,origin,safe(tang*sqrt(phase.y)+n*sqrt(1.-phase.y)),.85+.16*min(z,10.))?.59:1.;
 float floor=c.settings.x;
 float3 env=mix(mix(float3(.27,.355,.47),float3(.20,.21,.23),floor),float3(.36,.52,.78),saturate(n.y*.58+.47));
 float3 refl=reflect(-v,n);
 float3 r=radiance(p,refl,l,rough,floor);float specLen=500.;
 if(rough<.48||metal>.22){
  intersector<triangle_data,instancing> test;test.assume_geometry_type(geometry_type::triangle);test.force_opacity(forced_opacity::opaque);
  ray rr;rr.origin=origin;rr.direction=safe(refl+tang*(rough*rough*.38));rr.min_distance=.001;rr.max_distance=75.;
  auto hit=test.intersect(rr,scene,255);
  if(hit.type==intersection_type::triangle){
   const device Address &m=table[hit.instance_id];auto w=hit.triangle_barycentric_coord;
   Vertex s=m.verts[m.indices[3*hit.primitive_id]],b=m.verts[m.indices[3*hit.primitive_id+1]],f=m.verts[m.indices[3*hit.primitive_id+2]];
   float3 normal=safe((m.normal*float4(s.n.xyz*(1.-w.x-w.y)+b.n.xyz*w.x+f.n.xyz*w.y,0)).xyz);
   if(dot(normal,rr.direction)>0)normal=-normal;
   float sunlit=saturate(dot(normal,l));
   if(sunlit>.01&&blocked(scene,origin+rr.direction*hit.distance+normal*.002,l,140.))sunlit=0.;
   r=s.paint.rgb*(.24+.18*normal.y+sunlit*1.04);specLen=hit.distance;
  }
 }
 float3 spec=r*reflectance*(1.-rough*.57);
 float3 direct=(base*(1.-metal)*(1.-fres)/3.14159+min(float3(6),D*V*fres))*nl*vis*float3(3.78,3.57,3.3);
 float3 color=direct+occ*(env*base*(1.-metal)+spec);
 color+=base*.021+pow(saturate(1.-nv),4.)*.092*float3(.6,.77,1.);
 float2 previous=a.before.xy/max(.001,a.before.w);
 float2 xy=(previous*float2(.5,-.5)+.5)*c.jit.zw-(a.position.xy-c.jit.xy);
 return {half4(half3(color),1),half4(half3(n),rough),half4(half3(base),metal),half4(half2(xy),specLen,z)};
}
// The cloud bank is a world-space density field. The camera moves above
// it in kilometres, including when banking or shooting a vertical plan view.
// Weather goes here
kernel void smoothLight(texture2d<half,access::read> raw [[texture(0)]],texture2d<half,access::read> normals [[texture(1)]],texture2d<half,access::read> bases [[texture(2)]],texture2d<half,access::write> out [[texture(3)]],uint2 p [[thread_position_in_grid]]){
 float4 v=float4(raw.read(p));float3 sum=v.rgb;float weight=1.;
 if(v.w>.99){
  float3 n=float3(normals.read(p).rgb),b=float3(bases.read(p).rgb);
  for(int y=-2;y<=2;y++)for(int x=-2;x<=2;x++){
   if(x==0&&y==0)continue;
   uint2 q=uint2(int2(p)+int2(x,y));
   float3 bn=float3(bases.read(q).rgb)-b;
   float3 diff=float3(normals.read(q).rgb)-n;
   float3 col=float3(raw.read(q).rgb);
   float w=exp(-dot(diff,diff)*40.-dot(bn,bn)*450.-float(x*x+y*y)*.17);
   sum+=col*w;weight+=w;
  }
 }
 out.write(half4(half3(sum/weight),v.a),p);
}
// Airfield goes here
kernel void atmosphere(texture2d<half,access::read> surface [[texture(0)]],texture2d<half,access::write> result [[texture(1)]],
 texture3d<half> noise [[texture(2)]],constant Lens &c [[buffer(0)]],instance_acceleration_structure scene [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
 float4 v=float4(surface.read(p));
 if(v.a<.999){
  float2 ndc=((float2(p)+.5-c.jit.xy)/c.jit.zw-.5)*float2(2.,-2.);
  float3 d=safe(c.forward.xyz+c.right.xyz*(ndc.x-c.proj[2][0])/c.proj[0][0]+c.up.xyz*(ndc.y-c.proj[2][1])/c.proj[1][1]);
  float3 bg=c.settings.x>.5?airport(noise,c.eye.xyz,d,c.sun.xyz,float2(p),scene):clouds(noise,c.eye.xyz,d,c.sun.xyz,c.timing.x,float2(p));
  v.rgb+=bg*(1.-v.a);
 }
 result.write(half4(half3(v.rgb),1),p);
}
kernel void resolve(texture2d<half,access::read> original [[texture(0)]],texture2d<half,access::read> fx [[texture(1)]],
 texture2d<half,access::write> result [[texture(2)]],texture2d<half,access::read> raw [[texture(3)]],constant float4 &cfg [[buffer(0)]],uint2 p [[thread_position_in_grid]]){
 float3 c=float3(original.read(p).rgb),b=float3(fx.read(p).rgb);
 float3 lo=c,hi=c;
 for(int i=-1;i<=1;i++)for(int j=-1;j<=1;j++){
  float3 v=float3(original.read(uint2(clamp(int2(p)+int2(i,j),int2(0),int2(original.get_width()-1,original.get_height()-1)))).rgb);
  lo=min(lo,v);hi=max(hi,v);
 }
 float w=raw.read(p).a>.97h?.81:.17;
 result.write(half4(half3(mix(c,clamp(b,lo-.03,hi+.03),w*(1.-cfg.z))),1),p);
}
float3 tone(float3 c){
 c=max(0.,c);
 float3 film=c*(1.96*c+.09)/(c*(1.86*c+.68)+.19);
 return pow(saturate(film),float3(.45455));
}
kernel void grade(texture2d<half,access::read> image [[texture(0)]],texture2d<half,access::read> caption [[texture(1)]],
 texture2d<half,access::read> air [[texture(2)]],texture2d<half,access::read> lines [[texture(3)]],device uchar4 *pixels [[buffer(0)]],constant Lens& c [[buffer(1)]],uint2 p [[thread_position_in_grid]]){
 float2 uv=(float2(p)+.5)/c.jit.zw;
 float2 u=uv*float2(1280,720);
 float3 raw=float3(image.read(p).rgb);
 if(air.read(p).a<.01h){
  // Optical defocus applies only to the scenery, never to the labels
  // or to geometry in front of the sky.
  float weight=1.;
  for(int i=-3;i<=3;i++)for(int j=-3;j<=3;j++){
   if(i*i+j*j>10||i*i+j*j==0)continue;
   uint2 pos=uint2(clamp(int2(p)+int2(i,j),int2(0),int2(c.jit.zw)-1));
   if(air.read(pos).a>.0h)continue;
   float w=1.-.068*float(i*i+j*j);
   raw+=float3(image.read(pos).rgb)*w;weight+=w;
  }
  raw/=weight;
 }
 float3 rgb=tone(raw*c.timing.y*(1.-.47*dot(uv-.5,uv-.5)));
 float4 airFlow=float4(lines.read(p));
 rgb=rgb*(1.-airFlow.a)+airFlow.rgb;
 float4 ui=float4(caption.read(p));
 bool rail=u.y>=676.;
 float opacity=rail?1.:c.timing.w;
 // The corner treatment fades before the middle of the plane. Leave the
 // opposite side at its original brightness even on high white cloud.
 if(!rail&&abs(c.settings.z)>.01){
    float ax=c.settings.z<0.?1.-uv.x:uv.x;
    float shade=(1.-smoothstep(.145,.52,ax))*(1.-smoothstep(.068,.32,abs(uv.y-c.settings.w)));
    rgb=mix(rgb,float3(.012,.043,.09),shade*.696*opacity);
 }
 rgb=rgb*(1.-ui.a*opacity)+ui.rgb*opacity;
 if(u.y>=676.&&u.y<679.)rgb=mix(float3(.45,.56,.69),float3(1.,.105,.17),step(uv.x,c.settings.y));
 rgb+=float3((hash(float2(p)+floor(c.timing.x*30.))-.5)*.008);
 pixels[p.y*image.get_width()+p.x]=uchar4(uchar3(saturate(rgb*c.timing.z)*255.+.5),255);
}
