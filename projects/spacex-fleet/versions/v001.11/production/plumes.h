// Rims measured in the captured GLBs, in local metres. Base.w is the *open*
// radius, not a width on the image plane. A shared transform moves gas, light
// and hardware together through rotation, stage separation and landing.
void jetsAt(M m,string type,float len,float gain=1,float blue=0){
 if(len<.02f||gain<.001f)return;
 bool fh=type=="falcon-heavy",big=type=="super-heavy-b23",ship=type=="ship"||type=="six";
 bool many=fh||big||type=="falcon-9"||type=="six";
 vector<P> positions;
 if(type=="single")positions={P{0,0,0}};
 else if(type=="sn")positions={P{0,.94958,.964},P{.83485,.94958,-.482},P{-.83485,.94958,-.482}};
 else if(type=="triple")positions.assign(hubs.at("super-heavy-b23").end()-3,hubs.at("super-heavy-b23").end());
 else if(ship){
  positions={P{0,.072,1.089},P{.9431,.072,-.5445},P{-.9431,.072,-.5445}};
  if(type=="six")positions.insert(positions.end(),{P{2.58335,.026,1.4915},P{0,.026,-2.983},P{-2.58335,.026,1.4915}});
 }else positions=hubs.at(type);
 const float clock=jetClock();
 const int baseIndex=int(jets.size());
 for(size_t i=0;i<positions.size();i++){
  P pos=positions[i];
  if(big)pos.y=i<20?.247f:i<30?.068f:0.f;
  const float seed=2.341f*(baseIndex+i)+1.285f;
  const bool vacuum=ship&&i>=3;
  float r=big||type=="triple"||ship?(vacuum?1.143f:.571f):type=="sn"?.5435f:cut.beat==28?.469f:.444f;
  float wave=1.f+.032f*sinf(clock*21.f+seed)+.038f*sinf(clock*14.4f+seed*3.74f);
  float v=len*wave;
  // The short engine-resolved regions end in one turbulent wake per core.
  if(many)v=min(len, r*(15.1f+2.1f*sinf(seed*1.91f+clock*5.2f)+1.2f*hit)*wave);
  if(cut.beat==88||cut.beat==59||cut.beat==137)v=len;
  P a=point(m,pos),b=point(m,pos-P{0,max(.25f,v),0});
  float slope=many?.132f:blue>.5f?.140f:.185f;
  jets.push_back({simd_make_float4(a,r),simd_make_float4(b,slope),{gain,blue,seed,many?1.f:0.f}});
 }
 if(many){
  float r=big?4.86f:ship?3.76f:1.66f;
  for(int j=fh?-1:0;j<=(fh?1:0);j++){
   P a=point(m,P{4.25f*j,0,0}),b=point(m,P{4.25f*j,-len*(1.f+.038f*sinf(clock*12+j)+.024f*hit),0});
   jets.push_back({simd_make_float4(a,r),simd_make_float4(b,.175f),{gain,blue,13.41f+j*2.631f,2.f}});
  }
 }
 l.info.w=max(l.info.w,gain);
}
