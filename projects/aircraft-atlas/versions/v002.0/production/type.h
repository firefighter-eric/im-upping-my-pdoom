T captions(NSDictionary *shot){
 vector<unsigned char> pixels(W*H*4);
 auto space=CGColorSpaceCreateDeviceRGB();
 auto ctx=CGBitmapContextCreate(pixels.data(),W,H,8,W*4,space,uint32_t(kCGImageAlphaPremultipliedLast)|uint32_t(kCGBitmapByteOrder32Big));
 auto fill=[&](F col){CGContextSetRGBFillColor(ctx,col.x,col.y,col.z,col.w);};
 auto rect=[&](float x,float y,float w,float h,F color){fill(color);CGContextFillRect(ctx,CGRectMake(x,H-y-h,w,h));};
 auto text=[&](NSString *label,float x,float y,float size,NSString*font,F color,float align=0,float tracking=0){
  auto face=CTFontCreateWithName((__bridge CFStringRef)font,size,nullptr);
  NSDictionary* attr=@{(__bridge NSString*)kCTFontAttributeName:(__bridge id)face,(__bridge NSString*)kCTForegroundColorFromContextAttributeName:@YES,(__bridge NSString*)kCTKernAttributeName:@(tracking)};
  auto str=[[NSAttributedString alloc] initWithString:label attributes:attr];auto line=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)str);
  double width=CTLineGetTypographicBounds(line,nil,nil,nil);
  fill(color);CGContextSetTextPosition(ctx,x-align*width,H-y);CTLineDraw(line,ctx);CFRelease(line);CFRelease(face);
 };
 F white={1,1,1,1},red={1,.11,.18,1},fog={.84,.91,.98,1},navy={.022,.05,.097,.89};
 NSString *chn=@"PingFangSC-Semibold",*en=@"DINCondensed-Bold",*num=@"Menlo-Bold";
 NSArray *rail=@[@"动力",@"干线客机",@"空中货舱",@"特殊构型",@"战斗机",@"可变几何",@"黑鸟与飞翼",@"翼展对照"];
 int chapter=[shot[@"chapter"] intValue];
 rect(0,683,W,37,navy);
 for(int j=0;j<8;j++){
  if(j==chapter)rect(j*160,683,160,37,F{.79,.05,.13,.76});
  rect(j*160,683,1,37,F{1,1,1,.17});text(rail[j],(j+.5)*160,707,16,chn,j==chapter?white:fog,.5,1);
 }
 if(![shot[@"silent"] boolValue]){
  bool right=[shot[@"side"] intValue]<0;
  float x=right?1220:60,y=[shot[@"high"] boolValue]?90:521;
  NSString *title=shot[@"title"],*sub=shot[@"desc"];float align=right?1:0;
  float size=[shot[@"point"] floatValue]?:62;
  NSString *cap=shot[@"stat"]?:shot[@"cap"]?:[NSString stringWithFormat:@"AIRCRAFT     /     %02d",[shot[@"id"] intValue]];
  text(cap,x,y,14,num,fog,align,1.3);
  rect(x-(right?221:0),y+13,221,1,F{1,1,1,.48});
  rect(x-(right?48:0),y+12,48,4,red);
  text(title,x,y+79,size,en,white,align,.7);
  text(sub,x,y+112,21,chn,white,align,.45);
 }
 if(shot[@"duo"]&&[shot[@"measure"] boolValue]){
  for(int i=0;i<2;i++){
   float left=i?262:92,right=i?1174:210,y=465,center=(left+right)*.5;
   rect(left,y,right-left,1.6,F{.023,.087,.16,.82});
   for(float x:{left,right})rect(x-1,y-6,2,13,red);
   rect(center-(i?101:87),y-36,i?202:174,30,F{.018,.055,.116,.86});
   text(i?@"AN-225  /  88.40 m":@"P-51D  /  11.28 m",center,y-15,15,num,white,.5,0);
  }
 }
 CGContextRelease(ctx);CGColorSpaceRelease(space);
 auto d=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:MTLPixelFormatRGBA8Unorm width:W height:H mipmapped:NO];
 d.usage=MTLTextureUsageShaderRead;d.storageMode=MTLStorageModeShared;
 auto t=[device newTextureWithDescriptor:d];[t replaceRegion:MTLRegionMake2D(0,0,W,H) mipmapLevel:0 withBytes:pixels.data() bytesPerRow:W*4];return t;
}
