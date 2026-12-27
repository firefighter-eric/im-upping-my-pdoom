// Local participating media in metres. Keep the same 3-D noise volume as
// the pad smoke, with different advection velocities for each phase.
// The returned interval is always clipped to the first opaque intersection.
float2 gasInterval(float3 o,float3 d,float radius,float bottom,float top,float farT) {
    float a=dot(d.xy,d.xy), b=dot(o.xy,d.xy), c=dot(o.xy,o.xy)-sq(radius);
    float disc=b*b-a*c;
    if(disc<0 || (a<1.e-10f && c>0))return 0;
    float2 h=a<1.e-10f?float2(0,farT):(-b+float2(-1,1)*sqrt(disc))/a;
    float2 v=(float2(bottom,top)-o.z)/(d.z+copysign(1.e-8f,d.z));
    return float2(max(max(0.f,h.x),min(v.x,v.y)),min(min(farT,h.y),max(v.x,v.y)));
}
float plumeRadius(float z,float ring,bool ascent) {
    return ascent ? 4.76f-1.17f*sm(1.f,13.f,z)+.050f*z :
        1.54f+1.55f*ring+.040f*z;
}
// Refraction from density gradients on the hot side of the mixing layer.
// Return a pivot on the ray so the renderer can trace the background from
// that point without displacing foreground hardware.
float4 refractWake(float3 eye,float3 ray,float stop,constant Cue &c,Grid cells) {
    constant Exposure &e=c.ships[int(c.focus.z)];
    float gate=sm(98.f,161.f,c.right.w)*sm(.3f,5.2f,e.fx.y)*e.fx.w;
    if(gate<.001f)return 0;
    bool ascent=e.axis.w==1.f;
    float4 inv=e.orient*float4(-1,-1,-1,1);
    float3 o=rotateBody(inv,eye-e.base.xyz),d=rotateBody(inv,ray);
    float2 window=gasInterval(o,d,ascent?19.f:12.f,-1.36f*e.fx.y,-.22f,stop-.3f);
    if(window.y<=window.x)return 0;
    float t=clamp(-dot(o.xy,d.xy)/max(.0001f,dot(d.xy,d.xy)),window.x,window.y);
    float3 p=o+t*d;
    float z=-p.z;
    float w=plumeRadius(z,returnRing(e),ascent);
    float r=length(p.xy)/w;
    float mask=sm(2.21f,1.13f,r)*sm(.25f,4.f,z)*sm(1.34f,.56f,z/e.fx.y)
              *sm(0.f,3.5f,window.y-window.x)*sm(375.f,93.f,t);
    if(mask<.001f)return 0;
    float clock=c.right.w;
    float3 u=float3(p.xy*1.14f,z*.79f-clock*.244f);
    float3 v=turn(u*.55f+clock*float3(.005f,.003f,.057f));
    float2 tilt=float2(curl(cells,u),curl(cells,u+3.7f))+.68f*float2(curl(cells,v),curl(cells,v+5.84f));
    float3 bend=c.right.xyz*tilt.x+c.up.xyz*tilt.y;
    return float4(bend*.011f*mask*gate,t);
}

// Integrate a plume volume *around* the discrete shock cells. A fast,
// stretched central stream drags a slower irregular mixing layer along
// the periphery. The fluid field is independent of viewing azimuth.
float4 hotGas(float3 eye,float3 ray,float stop,constant Exposure &e,Grid cells,float clock,float jitter){
    float span=e.fx.y;
    float gate=sm(92,149,clock)*sm(.1f,3.2f,span)*e.fx.w;
    if(gate<.001f)return 0;
    bool ascent=e.axis.w==1.f;
    float ring=returnRing(e);
    float4 inv=e.orient*float4(-1,-1,-1,1);
    float3 o=rotateBody(inv,eye-e.base.xyz),d=rotateBody(inv,ray);
    // Share the conservative gate radius used in the handoff test.
    float extent=min(ascent?23.f:14.f,2.85f*e.fx.z+2.f);
    float2 window=gasInterval(o,d,extent,-1.31f*span,2.9f,stop);
    if(window.y<=window.x)return 0;
    float mu=saturate(dot(ray,keyDir));
    float3 sunlight=float3(.43f,.53f,.69f)+float3(.96f,.74f,.57f)*(.45f+2.3f*powr(mu,13.f));
    int count=clamp(int(ceil((window.y-window.x)*1.1f)),9,36);
    float ds=(window.y-window.x)/float(count);
    float3 color=0;
    float T=1;
    float scale=ascent?1.f:.70f;
    for(int k=0;k<count;k++){
        float3 p=o+d*(window.x+(float(k)+jitter)*ds);
        float z=-p.z, q=max(0.f,z)/span;
        float w=plumeRadius(max(z,0.f),ring,ascent);
        float radius=length(p.xy);
        if(radius>2.75f*w+2.f)continue;
        // Roll larger structures slowly, shear small hot structures downstream.
        float3 u=float3(p.xy/scale,z);
        float3 g=float3(u.xy*.201f,z*.156f-.143f*clock);
        float large=curl(cells,turn(g));
        float small=curl(cells,turn(g.zxy*2.34f+large*.44f+clock*.019f));
        float stretch=curl(cells,float3(u.xy*.87f+large*.64f,z*.184f-clock*.318f));
        float fine=curl(cells,float3(u.xy*2.03f+small,z*.69f-clock*.563f));
        float variation=large+.54f*small+.22f*fine;
        float progress=sm(.15f,ascent?21.f:10.f,z);
        float folding=curl(cells,turn(float3(u.xy*.107f,z*.24f-.285f*clock)+.47f*variation));
        float irregular=radius/w+(.36f+.53f*q)*variation*progress+.21f*folding;
        float body=sm(1.22f,.42f,irregular)*sm(1.11f,.45f,q+.31f*variation);
        float joint=sm(1.27f,ascent?19.6f:8.7f,z+stretch*3.2f);
        float pattern=sm(-.21f,.45f,stretch+.61f*small+.39f*fine+.58f*folding);
        pattern=.045f+1.64f*pattern*pattern;
        float ribbons=sm(.49f,.92f,irregular)*sm(1.63f,.82f,irregular)*sm(.017f,.47f,variation+.75f*stretch);
        float shock=.80f+.24f*cos(z*1.46f-.0061f*sq(z)+large*2.f+small);
        float3 pale=mix(float3(.22f,.48f,1.61f),float3(1.77f,.94f,.51f),progress);
        float3 ember=mix(float3(1.64f,.25f,.044f),float3(.96f,.14f,.038f),sm(.21f,.91f,q));
        float3 hot=mix(pale,ember,saturate((ascent?.21f:.085f)+q*.64f+irregular*.26f-.36f*stretch));
        float tail=sm(1.26f,.41f,q+.35f*variation);
        float3 flame=(hot*(.67f*body*shock)+ember*ribbons*tail*1.26f)*pattern*joint;
        float streamlet=sm(.152f,.45f,stretch+.26f*fine)*sm(1.41f,.71f,irregular);
        flame+=float3(1.68f,.88f,.69f)*streamlet*joint*tail;
        float jacket=bell((irregular-1.22f-.19f*small)/(.36f+.22f*q))+
            .33f*bell((irregular-1.61f)/(.57f+.10f*q));
        float rolled=sm(-.17f,.43f,variation+.21f*stretch);
        float mist=jacket*(.062f+1.86f*rolled*rolled)*sm(-1.4f,8.8f,z)*sm(1.28f,.66f,q);
        float fade=sm(extent,extent-1.4f,radius);
        float alpha=1.f-exp(-mist*ds*(ascent?.032f:.053f)*gate*fade);
        float3 scattered=mix(float3(.17f,.165f,.21f),sunlight,.42f+.39f*rolled)
            +float3(1.8f,.58f,.20f)*bell((irregular-.82f)/.73f)*(.66f+.34f*pattern)*sm(1.1f,.12f,q);
        color+=T*(scattered*alpha+flame*gate*ds*(ascent?.185f:.325f)*fade);
        T*=1.f-alpha;
    }
    return float4(color,1.f-T);
}

// Moisture flashes along the cold side and sheds from the fins. The fields
// ride the moving vehicle, with downstream velocity reversed on descent.
float4 slipstream(float3 eye,float3 ray,float stop,constant Cue &c,Grid cells,float jitter){
    constant Exposure &e=c.ships[int(c.focus.z)];
    bool ascent=e.axis.w==1.f, ship=e.axis.w==2.f;
    float clock=c.right.w;
    float humidity=ascent?sm(97.f,167.f,clock)*sm(1080.f,535.f,e.base.z):
        sm(93.f,332.f,e.base.z)*sm(1650.f,1120.f,e.base.z);
    if(humidity<.001f)return 0;
    float4 inv=e.orient*float4(-1,-1,-1,1);
    float3 o=rotateBody(inv,eye-e.base.xyz),d=rotateBody(inv,ray);
    float top=ship?49.f:ascent?78.f:86.f;
    float2 window=gasInterval(o,d,12.8f,-6.f,top,stop);
    if(window.y<=window.x)return 0;
    float3 sun=rotateBody(inv,keyDir);
    float mu=saturate(dot(ray,keyDir));
    float3 rim=float3(1.f,.79f,.55f)*powr(mu,15.f)*1.58f;
    float3 shift=c.ships[39].base.xyz;
    // Broadside flight has weaker attached streaks. The local orientation
    // shapes the layer, but never rotates the history of its displacement.
    float attachment=ship?.48f+.52f*sm(.30f,.94f,abs(e.axis.z)):1.f;
    float3 col=0;
    float T=1.f;
    int n=26;
    float ds=(window.y-window.x)/float(n);
    for(int i=0;i<n;i++){
        float3 p=o+d*(window.x+(float(i)+jitter)*ds);
        float r=length(p.xy);
        if(r<4.37f||r>12.f)continue;
        float3 uv=p*float3(1.f,1.f,.24f)+shift;
        float3 eddy=turn(uv*.196f);
        uv.xy+=float2(curl(cells,eddy),curl(cells,eddy+2.51f))*1.38f;
        float broad=curl(cells,turn(uv*.361f));
        float streak=curl(cells,uv*1.28f+broad*.63f);
        float fine=curl(cells,turn(uv*2.18f+clock*.009f));
        float density=sm(.049f,.45f,broad+.51f*streak+.23f*fine);
        float lobe=sm(-5.8f,11.f,p.z)*sm(top,top-13.f,p.z);
        float rime=bell((r-4.73f-.67f*broad)/(.51f+1.24f*density));
        float fin=ship?sm(37.f,19.f,p.z):ascent?sm(32.f,65.f,p.z):sm(38.f,69.f,p.z);
        float sheet=bell((r-6.45f-1.47f*broad)/1.63f)*fin;
        float coverage=(rime*.86f+sheet*.71f)*density*lobe*humidity*attachment;
        float a=1.f-exp(-coverage*(ascent?.108f:ship?.052f:.068f)*ds);
        float lit=sm(-.55f,.76f,dot(p.xy/r,sun.xy)+.41f*broad);
        col+=T*a*(mix(float3(.38f,.49f,.66f),float3(1.17f,1.16f,1.09f),lit)+rim);
        T*=1.f-a;
    }
    return float4(col,1.f-T);
}
