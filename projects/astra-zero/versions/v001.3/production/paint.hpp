// Two native frames per shutter exposure. Reuse contexts and glyphs for the entire shot.
using Pixels=vector<unsigned char>;
struct Exposure {
  Pixels data;
  CGContextRef ctx;
  Exposure():data(N*4) {
    ctx=CGBitmapContextCreate(data.data(),PW,PH,8,PW*4,cs,CGBitmapInfo(kCGImageAlphaPremultipliedLast)|kCGBitmapByteOrder32Big);
    if(!ctx) abort();
    CGContextTranslateCTM(ctx,0,PH);CGContextScaleCTM(ctx,PX,-PX);
    CGContextSetLineJoin(ctx,kCGLineJoinRound);
  }
  ~Exposure(){CGContextRelease(ctx);}
};
struct Studio {
  Exposure layers[samples];
  static constexpr int step=8*PX, nx=W/8,ny=H/8;
  vector<float> blur=vector<float>(nx*ny*3),tmp=blur;
  vector<unsigned char> field=vector<unsigned char>(N),grain=vector<unsigned char>(65536+16);
  Studio(){
    for(int i=0;i<grain.size();i++)grain[i]=round(4.6*rnd(i)+.17);
    for(int y=0;y<PH;y++)for(int x=0;x<PW;x++){
       float a=2.f*x/PW-1.f,b=2.f*y/PH-1.f;
       field[y*PW+x]=round((a*a+b*b)*22.8f);
    }
  }
  void frame(int f,Pixels &out){
    for(int i=0;i<samples;i++){
      c=layers[i].ctx; double t=(f+i*.10)/60.;
      if(t*tempo/60<88)plate(t); else story(t);
      CGContextFlush(c);
    }
    bool paper=paperBeat(f*tempo/3600.);
    auto a=layers[0].data.data(),b=layers[1].data.data();
    // Four-by-four area estimate for the wide-radius halation.
    for(int y=0;y<ny;y++)for(int x=0;x<nx;x++){
      int sums[3]={};
      for(int sy=step/8;sy<step;sy+=step/4)for(int sx=step/8;sx<step;sx+=step/4){
        auto p=a+4*((y*step+sy)*PW+x*step+sx);
        for(int k=0;k<3;k++)sums[k]+=max(0,int(p[k])-140);
      }
      for(int k=0;k<3;k++)blur[(y*nx+x)*3+k]=sums[k]/16.f;
    }
    for(int d:{1,2,4}){
      for(int y=0;y<ny;y++)for(int x=0;x<nx;x++)for(int k=0;k<3;k++){
        int j=(y*nx+x)*3+k;
        tmp[j]=(blur[j]*2+blur[j-3*min(d,x)]+blur[j+3*min(d,nx-x-1)])*.25f;}
      for(int y=0;y<ny;y++)for(int x=0;x<3*nx;x++){
        int j=y*nx*3+x;
        blur[j]=(tmp[j]*2+tmp[j-3*nx*min(y,d)]+tmp[j+3*nx*min(ny-y-1,d)])*.25f;}}
    for(int y=0;y<PH;y++)for(int x=0;x<PW;x+=16){
      int j=y*PW+x,z=3*(y/step*nx+x/step);
      uint8x16x4_t aa=vld4q_u8(a+4*j), bb=vld4q_u8(b+4*j),res;
      auto vign=vld1q_u8(&field[j]);
      if(paper)vign=vshrq_n_u8(vign,1);
      auto noise=vld1q_u8(&grain[(j+147583u*f+71*y)&65535]);
      for(int k=0;k<3;k++){
        auto v=vrhaddq_u8(aa.val[k],bb.val[k]);
        auto lo=vmull_u8(vget_low_u8(v),vget_low_u8(vign));
        auto hi=vmull_high_u8(v,vign);
        auto shade=vcombine_u8(vrshrn_n_u16(lo,8),vrshrn_n_u16(hi,8));
        auto halo=vdupq_n_u8(round(blur[z+k]*(paper?.02f:k==0?.27f:.15f)));
        res.val[k]=vqaddq_u8(vqsubq_u8(vsubq_u8(v,shade),vdupq_n_u8(2)),vaddq_u8(noise,halo));
      }
      res.val[3]=vdupq_n_u8(255);vst4q_u8(out.data()+4*j,res);
    }
  }
};
struct Slot{Pixels pixels=Pixels(N*4);mutex m;condition_variable cv;bool ready=false;};
int main(int argc,char**argv){
  int start=argc>1?atoi(argv[1]):0, n=argc>2?atoi(argv[2]):totalFrames;
  if(start<0||n<1||start+n>totalFrames)return 2;
  const int workers=min(n,5);
  vector<Slot> slots(workers);
  vector<thread> threads;
  for(int w=0;w<workers;w++)threads.emplace_back([&,w]{
    Studio studio;
    auto &s=slots[w];
    for(int j=w;j<n;j+=workers){
      unique_lock<mutex> lock(s.m);s.cv.wait(lock,[&]{return !s.ready;});
      studio.frame(start+j,s.pixels);s.ready=true;lock.unlock();s.cv.notify_one();}
  });
  for(int j=0;j<n;j++){
    auto &s=slots[j%workers];unique_lock<mutex> lock(s.m);s.cv.wait(lock,[&]{return s.ready;});
    if(fwrite(s.pixels.data(),1,s.pixels.size(),stdout)!=s.pixels.size())_Exit(3);
    s.ready=false;lock.unlock();s.cv.notify_one();
    if(n==totalFrames&&j%600==599)fprintf(stderr,"frame %d / %d\n",j+1,totalFrames);
  }
  for(auto &t:threads)t.join();
}
