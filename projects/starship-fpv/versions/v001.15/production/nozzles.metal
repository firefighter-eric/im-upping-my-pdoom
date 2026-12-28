// Resolve the first few metres of the exhaust in the local frame of the
// moving GLB. Cones terminate on the nearest opaque surface. The wide plume
// and its billows still come from the Flight 16 field beyond this region.
float returnRing(constant Exposure &e) {
    return int(e.axis.w)==1 ? 1.f : (int(e.axis.w)==3 ? 1.f-sm(4.12f,5.22f,e.fx.x) : 0.f);
}
float3 plumeTemperature(constant Exposure &e) {
    if(int(e.axis.w)==1)return float3(1.f,.61f,.382f);
    return mix(float3(.63f,.78f,1.0f),float3(1.f,.56f,.275f),
               sm(2.57,3.05,e.fx.x)*sm(4.54,3.16,e.fx.x));
}
float3 nozzleCones(float3 eye,float3 ray,float limit,constant Exposure &e,Grid cells,float frame){
    float gate=sm(90,124,frame)*sm(.1,1.6,e.fx.y)*e.fx.w;
    if(gate<.001f)return 0.f;
    int type=int(e.axis.w);
    float live=min(type==1?22.8f:14.4f,e.fx.y*1.07f);
    float3 rel=eye-e.base.xyz;
    float nearT=clamp(dot(-rel,ray),0.f,limit);
    float3 close=rel+ray*nearT;
    if(dot(close,close)>sq(live+7.f))return 0.f;
    float4 inverse=e.orient*float4(-1,-1,-1,1);
    float3 org=rotateBody(inverse,rel);
    float3 d=rotateBody(inverse,ray);
    float2 zclip=(float2(-live,.28f)-org.z)/(d.z+copysign(1.e-8f,d.z));
    float start=max(0.f,min(zclip.x,zclip.y));
    float end=min(limit,max(zclip.x,zclip.y));
    if(end<=start)return 0.f;
    float dxy=dot(d.xy,d.xy);
    float inv=1.f/max(dxy,.00001f);
    float t0=clamp(-dot(org.xy,d.xy)*inv,start,end);
    float2 offset=org.xy+d.xy*t0;
    if(dot(offset,offset)>sq(10.f))return 0.f;
    float ring=returnRing(e);
    float3 energy=0;
    float time=frame*.079f;
    // Three central bells, ten in the intermediate ring and twenty on the
    // perimeter of the full stack. The Ship uses the three centre engines.
    for(int layer=0;layer<3;layer++){
        if(layer==1&&ring<.001f)break;
        if(layer==2&&type!=1)break;
        int count=layer==2?20:layer==1?10:3;
        float radius=layer==2?4.369f:layer==1?2.54f:type==2?1.089f:.93f;
        float lip=layer==2?.247f:layer==1?.068f:type==2?.072f:0.f;
        float theta=(layer==2?-81.f:-90.f)*M_PI_F/180.f;
        float step=2*M_PI_F/float(count);
        float2 cs=float2(cos(theta),sin(theta));
        float2 phase=float2(cos(step),sin(step));
        for(int i=0;i<count;i++){
            float2 delta=org.xy-radius*cs;
            cs=float2(cs.x*phase.x-cs.y*phase.y,cs.x*phase.y+cs.y*phase.x);
            float t=clamp(-dot(delta,d.xy)*inv,start,end);
            float2 xy=delta+t*d.xy;
            if(dot(xy,xy)>sq(3.4f))continue;
            float z=clamp(lip-org.z-t*d.z,0.f,live);
            float age=z/live;
            float pulse=float(i)*.737f+float(layer)*.8f;
            // A train of compressions tapers with entrainment. Vary the
            // separation and phase between nozzles, including adjacent bells.
            float phaseCell=z*(2.47f+.093f*sin(2.7f*pulse)-.023f*z)+.82f*sin(pulse*3.f)+.24f*sin(pulse+time);
            float waves=cos(phaseCell);
            float w=.287f+.016f*z+(.121f+.028f*sin(pulse))*waves*exp(-.124f*z);
            float curlA=curl(cells,float3(1.16f*pulse,.17f*z,z*.44f-time));
            float curlB=curl(cells,float3(.37f*z,-pulse,z*.32f-1.7f*time));
            xy+=float2(curlA,curlB)*z*(.058f+.145f*sm(1.6f,15.f,z));
            float r2=dot(xy,xy)/sq(w);
            if(r2>10.f)continue;
            float cell=curl(cells,float3((xy+float2(pulse,0))*1.09f,z*.68f-2.1f*time));
            float flame=(1.f-sm(.14f,1.f,age+.24f*curlA+.08f*cell))*sm(0.f,.17f+min(w,.71f),end-start);
            flame*=sm(-.21f,.18f,lip-org.z-t*d.z)*(.98f+.11f*sin(time+pulse));
            float diamond=exp(-3.1f*r2)*(.97f-.95f*waves)*exp(-.136f*z);
            float jet=exp(-1.68f*r2)*max(.23f,.63f+.86f*cell+.38f*curlB);
            float edge=exp(-.58f*r2)*(.071f+.046f*waves);
            float3 core=float3(.092f,.341f,1.61f)*(jet+edge)+float3(.94f,1.21f,1.84f)*diamond;
            // Hot standing shocks repeat inside each bell's jet. Compression
            // stays attached to the nozzle while incandescence flows past.
            float focus=fract((phaseCell+.4f)*.15915494f+.5f)-.5f;
            float point=sm(.88f,.19f,abs(focus)*2.52f+length(xy)*3.36f);
            core+=float3(3.54f,4.04f,4.52f)*point*exp(-.13f*z);
            core+=float3(1.f,1.56f,2.66f)*bell(z/.93f)*exp(-1.87f*r2);
            float3 outer=(type==1?float3(1.55f,.648f,.34f):plumeTemperature(e))*(.85f*jet+edge);
            energy+=mix(core,outer,sm(3.1f,14.3f,z+1.27f*curlA))*flame*(layer?ring:1.f);
        }
    }
    return gate*energy*float3(1.11f,1.07f,1.51f)*(type==1?.47f:1.27f)/(1.f+energy*.28f);
}
