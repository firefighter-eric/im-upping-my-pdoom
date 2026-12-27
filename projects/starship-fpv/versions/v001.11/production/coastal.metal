// A sheet of broken coastal humidity between the ground field and the
// high cirrus. This is a world volume the camera can actually fly through.
float4 seaLayer(float3 eye,float3 ray,float limit,float clock,Grid cells,float jitter){
    float ramp=sm(104.f,179.f,clock);
    if(ramp<.001f)return 0;
    float3 wind=float3(1.78f,.62f,0.f)*(clock/30.f);
    float slope=ray.z-.029f*ray.x+.051f*ray.y;
    float z0=eye.z-.029f*eye.x+.051f*eye.y;
    float2 edges=(float2(612.f,855.f)-z0)/(slope+copysign(1.e-7f,slope));
    float a=max(1.f,min(edges.x,edges.y));
    float b=min(min(limit,1280.f),max(edges.x,edges.y));
    if(a>=b)return 0;
    float mu=saturate(dot(ray,keyDir));
    float3 solar=float3(1.f,.77f,.51f)*(.19f+1.62f*powr(mu,21.f)+2.3f*powr(mu,133.f));
    float3 col=0;
    float T=1.f;
    // Constant stratification eliminates changes of quadrature as the
    // clipped end crosses a sample interval during a fast descent.
    int n=22;
    float ds=(b-a)/float(n);
    for(int i=0;i<n;i++){
        float dist=a+(float(i)+jitter)*ds;
        float3 p=eye+ray*dist-wind;
        float3 field=p*float3(.0076f,.0092f,.014f);
        float bank=curl(cells,turn(field));
        float ragged=curl(cells,turn(field.zxy*2.84f+bank*.47f));
        float detail=curl(cells,turn(field.yzx*7.76f+ragged*.75f));
        // The low-contrast inner veil keeps a continuous sense of speed.
        // Leave broken, detailed clouds in the middle and far distance.
        float farDetail=sm(58.f,238.f,dist);
        float height=z0+dist*slope+71.f*bank+(11.f+17.f*farDetail)*ragged;
        float veil=bell((height-708.f)/42.f)+.30f*bell((height-782.f)/27.f);
        float coverage=sm(-.026f,.397f,bank+(.21f+.40f*farDetail)*ragged+(.045f+.25f*farDetail)*detail);
        float dens=(.084f+coverage*(.33f+.61f*farDetail))*veil*sm(1275.f,716.f,dist)*sm(1.f,46.f,dist)
                  *sm(612.f,648.f,z0+dist*slope)*sm(855.f,829.f,z0+dist*slope);
        float sunlight=sm(654.f,787.f,height+29.f*ragged+6.f*detail);
        float3 airLight=mix(float3(.32f,.39f,.54f),float3(.80f,.86f,.97f),sunlight)
                          +solar*(.5f+sunlight);
        float alpha=1.f-exp(-dens*ramp*.00425f*ds);
        col+=T*airLight*alpha;
        T*=1.f-alpha;
    }
    return float4(col,1.f-T);
}

// The descending exhaust hits the site first. Two expanding, wind-blown
// rolls of vapour and grit continue after the last three engines stop.
// Position follows the individual pad, independent of vehicle orientation.
float4 groundWash(float3 eye,float3 ray,float limit,constant Cue &c,Grid cells,float jitter){
    float phase=c.right.w;
    int type=int(c.ships[int(c.focus.z)].axis.w);
    if(type==1)return 0;
    bool ship=type==2;
    float age=(phase-(ship?1287.f:691.f))/30.f;
    float gate=sm(-3.15f,-.7f,age)*sm(ship?7.4f:8.4f,ship?.2f:1.15f,age);
    if(gate<.001f)return 0;
    float ceiling=ship?88.f:64.f;
    float3 start=eye-float3(ship?c.ships[39].center.xy:float2(0),0);
    float2 window=gasInterval(start,ray,156.f,1.f,ceiling+3.f,limit);
    if(window.x>=window.y)return 0;
    float mu=saturate(dot(ray,keyDir));
    constant Exposure &e=c.ships[int(c.focus.z)];
    float radius=29.f+11.6f*age, lift=sm(-2.2f,2.3f,age);
    float3 color=0;
    float T=1.f;
    int n=clamp(int(ceil((window.y-window.x)*.24f)),9,32);
    float ds=(window.y-window.x)/float(n);
    for(int i=0;i<n;i++){
        float3 p=start+ray*(window.x+(float(i)+jitter)*ds);
        p.xy-=float2(2.41f,-1.73f)*(age+1.2f);
        float r=length(p.xy);
        float2 radial=p.xy/max(.01f,r);
        float3 flow=float3(p.xy-10.f*radial*age,p.z-3.6f*age);
        float3 uv=flow*.066f;
        float large=curl(cells,turn(uv));
        float rolling=curl(cells,uv.yzx*2.14f+large*.77f+age*.28f);
        float fine=curl(cells,turn(uv.zxy*5.26f+rolling*.59f));
        float rough=large+.57f*rolling+.24f*fine;
        float h=p.z-24.f*rough;
        float edge=r-radius-15.f*large;
        float wall=bell(edge/(16.f+26.f*lift))*bell((h-13.f-12.f*lift)/(15.f+14.f*lift));
        float bank=bell((edge-34.f)/29.f)*bell((h-9.f-7.f*lift)/17.f);
        float core=bell(r/(10.f+13.f*lift))*sm(ceiling+1.f,ceiling*.56f,h)*sm(3.6f,-.1f,age);
        float density=(wall+.47f*bank+.40f*core)*(.13f+1.28f*sm(-.17f,.39f,rough));
        density*=sm(1.f,8.f,p.z)*sm(ceiling+3.f,ceiling-10.f,p.z)*sm(156.f,118.f,r);
        float alpha=1.f-exp(-ds*density*(ship?.0156f:.0265f)*gate);
        float key=sm(-.65f,1.f,dot(radial,keyDir.xy)+.65f*rolling+.026f*(p.z-9.f));
        float3 dust=mix(float3(.17f,.14f,.12f),float3(.795f,.591f,.39f),key);
        float3 mist=mix(float3(.24f,.29f,.37f),float3(.965f,.839f,.714f),key);
        float3 source=mix(dust,mist,sm(8.f,38.f,p.z+13.f*rolling));
        source+=float3(1.f,.687f,.47f)*powr(mu,15.f)*(.19f+.79f*key);
        source+=float3(1.38f,.46f,.152f)*e.fx.w*bell(r/26.f)*sm(-2.33f,-.39f,age);
        color+=T*alpha*source;
        T*=1.f-alpha;
    }
    return float4(color,1.f-T);
}
