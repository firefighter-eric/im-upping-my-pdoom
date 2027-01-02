// Linear HDR environment captured at the camera's position, with the same
// absolute clock, direction of the sun, noise volume and cloud deck as the sky.
constant float PI_A=3.14159265359f;
kernel void skyCapture(texture3d<half> noise [[texture(0)]],
                       texture2d<half,access::write> map [[texture(1)]],
                       constant Lens& c [[buffer(0)]],uint2 p [[thread_position_in_grid]]){
 float2 uv=(float2(p)+.5f)/float2(map.get_width(),map.get_height());
 float a=(uv.x-.5f)*2*PI_A,b=(.5f-uv.y)*PI_A;
 float3 d=float3(sin(a)*cos(b),sin(b),cos(a)*cos(b));
 float3 light=clouds(noise,c.eye.xyz,d,c.sun.xyz,c.timing.x,float2(p));
 if(c.settings.x>.5)light=mix(float3(.14,.17,.2),light,smoothstep(-.03,.07,d.y));
 map.write(half4(half3(light),1),p);
}
constexpr sampler envSampler(coord::normalized,s_address::repeat,t_address::clamp_to_edge,filter::linear,mip_filter::linear);
float3 reflectedSky(texture2d<half> map,float3 rayDir,float perceptualRough){
 float2 uv=float2(atan2(rayDir.x,rayDir.z)/ (2.f*PI_A)+.5f,.5f-asin(clamp(rayDir.y,-1.f,1.f))/PI_A);
 float lod=log2(max(1.f,float(map.get_width())*.218f*perceptualRough*perceptualRough));
 return float3(map.sample(envSampler,uv,level(lod)).rgb);
}
float fifth(float u){float q=u*u;return q*q*u;}
float3 fresnel(float3 f0,float cosTheta){
 return f0+(1.f-f0)*fifth(1.f-saturate(cosTheta));
}
// Smith correlated visibility and Trowbridge-Reitz normal distribution.
float ggx(float r,float noL,float noV,float noH){
 float alpha=max(r*r,.0025f),a2=alpha*alpha;
 float d=(1.f-noH*noH)+a2*noH*noH;
 float vis=.5f/max(.000001f,noL*sqrt(noV*noV*(1.f-a2)+a2)+noV*sqrt(noL*noL*(1.f-a2)+a2));
 return a2*vis/max(PI_A*d*d,1.e-10f);
}
// The integrated specular response of a GGX lobe to a split-sum environment.
float3 brdfSky(float3 f0,float noV,float r){
 float4 v=float4(-1.f,-.0275f,-.572f,.022f)*r+float4(1.f,.0425f,1.04f,-.04f);
 float a=min(v.x*v.x,exp2(-9.28f*noV))*v.x+v.y;
 float2 ab=float2(-1.04f,1.04f)*a+v.zw;
 return max(0.f,f0*ab.x+ab.y);
}
struct Surface{
 float3 normal,base,emissive;
 float rough,metallic,coat,coatRough,alpha;
};
Surface unpack(float3 n,float4 paint,float r,float4 layer,float3 emissive){
 return {n,clamp(paint.rgb,0.f,1.f),emissive,clamp(r,.04f,1.f),saturate(paint.w),
         saturate(layer.x),clamp(layer.y,.04f,1.f),saturate(layer.z)};
}
struct Trace{float dist;Surface s;bool found;};
// Secondary rays can hit pigmented panels. Interpolate their linear pigment
// using the actual hit location, including layers behind the windscreen.
Trace traceSurface(instance_acceleration_structure scene,device const Address* table,
                   float3 p,float3 d,float reach){
 intersector<triangle_data,instancing> tracer;tracer.assume_geometry_type(geometry_type::triangle);
 tracer.force_opacity(forced_opacity::opaque);
 ray query;query.origin=p;query.direction=d;query.min_distance=.00024f;query.max_distance=reach;
 Trace result={};
 for(int face=0;face<5;face++){
  auto hit=tracer.intersect(query,scene,255);
  if(hit.type!=intersection_type::triangle)break;
  const device Address& data=table[hit.instance_id];
  uint idx=3*hit.primitive_id;
  Vertex A=data.verts[data.indices[idx]],B=data.verts[data.indices[idx+1]],C=data.verts[data.indices[idx+2]];
  float2 uv=hit.triangle_barycentric_coord;
  float3 w=float3(1.f-uv.x-uv.y,uv.x,uv.y);
  float3 n=safe((data.normal*float4(A.n.xyz*w.x+B.n.xyz*w.y+C.n.xyz*w.z,0.f)).xyz);
  if(dot(n,d)>0.f&&A.layer.w<.5f){query.min_distance=hit.distance+.00025f;continue;}
  if(dot(n,d)>0.f)n=-n;
  result.s=unpack(n,A.paint*w.x+B.paint*w.y+C.paint*w.z,A.n.w,
                  A.layer*w.x+B.layer*w.y+C.layer*w.z,A.emission.rgb);
  result.found=true;result.dist=hit.distance;
  break;
 }
 return result;
}
// Non-opaque BLEND panes attenuate sun and ambient light rather than
// blacking out the cockpit. There are no alpha masks or texture maps here.
float sunVisibility(instance_acceleration_structure scene,device const Address* table,float3 p,float3 l){
 intersector<triangle_data,instancing> tracer;tracer.assume_geometry_type(geometry_type::triangle);
 tracer.force_opacity(forced_opacity::opaque);
 ray query;query.origin=p;query.direction=l;query.min_distance=.00036f;query.max_distance=130.f;
 float vis=1.f;
 for(int bounce=0;bounce<5;bounce++){
  auto hit=tracer.intersect(query,scene,255);
  if(hit.type!=intersection_type::triangle)break;
  const device Address& obj=table[hit.instance_id];
  const device Vertex& A=obj.verts[obj.indices[3*hit.primitive_id]];
  vis*=1.f-A.layer.z;
  if(vis<.001f)return 0.f;
  query.min_distance=hit.distance+.00045f;
 }
 return vis;
}
float3 diffuseField(float3 n,float onGround){
 float skyWeight=saturate(.5f+.5f*n.y);
 float3 under=mix(float3(.105,.151,.219),float3(.126,.131,.14),onGround);
 return mix(under,float3(.322,.438,.625),skyWeight);
}
struct Lighting {float3 body;float3 shine;};
// Layers are evaluated separately. The clear dielectric attenuates the base
// lobe twice along the light path and never replaces the paint colour.
Lighting illuminate(Surface s,float3 V,float3 L,float vis,float ao,float ground,
                    float3 reflection,float3 varnish,float footprint){
 float3 N=s.normal,H=safe(L+V);
 float nl=saturate(dot(N,L)),nv=max(.005f,saturate(dot(N,V)));
 float nh=saturate(dot(N,H)),vh=saturate(dot(V,H));
 float r=min(1.f,sqrt(s.rough*s.rough+footprint));
 float cr=min(1.f,sqrt(s.coatRough*s.coatRough+footprint));
 float3 f0=mix(float3(.04f),s.base,s.metallic);
 float3 F=fresnel(f0,vh);
 float3 sun=float3(3.78,3.57,3.3)*nl*vis;
 float coatV=s.coat*(.04f+.96f*fifth(1-nv));
 float coatL=s.coat*(.04f+.96f*fifth(1-nl));
 float coatH=s.coat*(.04f+.96f*fifth(1-vh));
 float keep=(1-coatV)*(1-coatL);
 float3 pigment=s.base*(1.f-s.metallic);
 float3 body=pigment*((1.f-F)*sun*(keep/PI_A)+diffuseField(N,ground)*(1.f-fresnel(f0,nv))*(1-coatV)*ao);
 float3 direct=F*ggx(r,nl,nv,nh)*keep;
 if(s.coat>0.f)direct+=coatH*ggx(cr,nl,nv,nh);
 // Limit only the unresolved solar peak in scene linear, before filmic rolloff.
 float3 gloss=min(direct,9.f)*sun;
 gloss+=brdfSky(f0,nv,r)*reflection*(1.f-coatV)*(1.f-s.coat*.04f);
 if(s.coat>0.f)gloss+=s.coat*brdfSky(float3(.04f),nv,cr)*varnish;
 return {max(body,0.f)+s.emissive,max(gloss,0.f)};
}
float3 transmitted(instance_acceleration_structure scene,device const Address* table,
                   texture2d<half> map,float3 p,float3 d,float3 L,float ground){
 float3 rgb=0;
 float trans=1.f;
 for(int i=0;i<5;i++){
  Trace h=traceSurface(scene,table,p,d,80.f);
  if(!h.found){rgb+=trans*reflectedSky(map,d,0.f);break;}
  p+=d*h.dist;
  Surface s=h.s;
  float3 org=p+s.normal*.0007f;
  float v=dot(s.normal,L)>0?sunVisibility(scene,table,org,L):0.f;
  float3 r=reflect(d,s.normal);
  // A short visibility probe separates cockpit instruments from sky.
  float fill=blocked(scene,org,r,1.7f)?.27f:.83f;
  Lighting lit=illuminate(s,-d,L,v,.61f,ground,reflectedSky(map,r,s.rough)*fill,
                          reflectedSky(map,r,s.coatRough)*fill,.00065f);
  rgb+=trans*s.alpha*(lit.body+lit.shine);
  trans*=1.f-s.alpha;
  if(trans<.001f)break;
  p+=d*.00039f;
 }
 return rgb;
}
fragment G airSurface(Out a [[stage_in]],constant Lens& c [[buffer(0)]],
                      instance_acceleration_structure scene [[buffer(2)]],device const Address* table [[buffer(3)]],
                      texture2d<half> map [[texture(0)]]){
 float3 p=a.point,n=safe(a.normal),v=safe(c.eye.xyz-p),l=c.sun.xyz;
 float3 dx=dfdx(n),dy=dfdy(n);
 float footprint=min(.018f,.12f*(dot(dx,dx)+dot(dy,dy)));
 // Primary sidedness is handled by the rasteriser before tracing any rays.
 if(dot(v,n)<0.f)n=-n;
 Surface s=unpack(n,a.paint,a.rough,a.layer,a.emission.rgb);
 float z=dot(p-c.eye.xyz,c.forward.xyz),pix=z/(c.proj[0][0]*c.jit.z)*2.f;
 float3 org=p+n*max(.00031f,min(pix*.06f,.0021f));
 float2 phase=fract(float2(hash(a.position.xy),hash(a.position.xy+float2(17.1,67.5)))+
                    round(c.timing.x*60.f)*float2(.618034,.428571));
 float3 t=safe(cross(n,abs(n.y)<.9f?float3(0,1,0):float3(1,0,0)));
 float3 b=cross(n,t);
 float theta=phase.x*(2.f*PI_A);
 float3 tangent=t*cos(theta)+b*sin(theta);
 float vis=dot(n,l)>0.f?sunVisibility(scene,table,org,safe(l+tangent*.0065f*phase.y)):0.f;
 float ao=0.f;
 for(int j=0;j<3;j++){
  float angle=theta+float(j)*2.0943951f;
  float3 dir=t*cos(angle)+b*sin(angle);
  float u=(float(j)+phase.y)/3.f;
  float3 hemi=safe(dir*sqrt(u)+n*sqrt(1.f-u));
  float limit=.6f+.066f*min(z,25.f);
  ao+=blocked(scene,org,hemi,limit)?.23f:1.f;
 }
 ao/=3.f;
 float ground=c.settings.x;
 float3 rr=reflect(-v,n);
 float specLen=500.f;
 float3 mirror=reflectedSky(map,rr,s.rough),varnish=reflectedSky(map,rr,s.coatRough);
 // Reflections see attached, animated parts in the current frame's world.
 float spread=min(s.rough,s.coat>0.f?s.coatRough:s.rough);
 float3 rayDir=safe(rr+tangent*spread*spread*.38f*sqrt(phase.y));
 Trace other=traceSurface(scene,table,org,rayDir,76.f);
 if(other.found){
  Surface hit=other.s;
  float3 q=org+rayDir*other.dist+hit.normal*.0007f;
  float lit=dot(hit.normal,l)>0.f?sunVisibility(scene,table,q,l):0.f;
  float3 r=reflect(rayDir,hit.normal);
  Lighting bounce=illuminate(hit,-rayDir,l,lit,.75f,ground,reflectedSky(map,r,hit.rough),
                              reflectedSky(map,r,hit.coatRough),.004f);
  float3 rgb=bounce.body+bounce.shine;
  specLen=other.dist;
  mirror=mix(mirror,rgb,hit.alpha*(1.f-smoothstep(.25f,.95f,s.rough)*.78f));
  varnish=mix(varnish,rgb,hit.alpha);
 }
 Lighting lit=illuminate(s,v,l,vis,ao,ground,mirror,varnish,footprint);
 float3 color=lit.body+lit.shine;
 if(a.emission.w>.5f&&s.alpha<1.f){
  float3 behind=transmitted(scene,table,map,p-v*.00044f,-v,l,ground);
  color=mix(behind,color,s.alpha);
 }
 float2 previous=a.before.xy/max(.001f,a.before.w);
 float2 xy=(previous*float2(.5,-.5)+.5)*c.jit.zw-(a.position.xy-c.jit.xy);
 float protect=s.alpha<1.f||any(s.emissive>0.f)?1.f:0.f;
 return {half4(half3(clamp(color,0.f,180.f)),1),half4(half3(n),s.rough),half4(half3(s.base),s.metallic),
         half4(half2(xy),specLen,z),half4(half3(s.emissive),protect)};
}
