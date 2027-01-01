// The chapter track and the visible rail share the exact source frame boundaries.
// The playhead moves linearly even when subject and camera clocks ramp.
void chapterBar(Paper &p,int frame){
 constexpr float rail=675,edge=11;
 auto x=[](float f){return edge+(W-2*edge)*f/3840.f;};
 float cursor=x(frame+.5f);
 p.block(0,rail+1,W,H-rail,0x090b10,.94);
 p.block(0,rail-1,W,4,0x090b10,.95);
 for(auto &c:chapters){
  float left=x(c.start),right=x(c.end),w=right-left;
  bool active=frame>=c.start&&frame<c.end;
  bool played=frame>=c.end;
  float start=left+2,end=right-2;
  if(active){
   p.block(left+1.5,rail+2,w-3,43,0x682319,.73);
   p.block(start,rail-1,end-start,4,0xbc4533,.81);
  }else{
   p.block(start,rail,end-start,3,played?0xf34a2d:0x545860);
  }
  if(active&&cursor>start)p.block(start,rail-1,min(cursor,end)-start,4,0xff572d);
  if(c.start)p.line(left,rail+14,left,rail+31,0xadb0bb,1,.26);
  int ink=active?0xffffff:played?0x969aa3:0xbec1c9;
  p.text(c.title,(left+right)*.5+.36,rail+29,active?19:18,ink,active?cn:"PingFangSC-Medium",.5,.45,1,w-18);
 }
 p.dot(cursor,rail+1,5.2,0x170c08,.89);
 p.dot(cursor,rail+1,4.5,ORANGE);
 p.dot(cursor,rail+1,2.24,0xffffff);
}
