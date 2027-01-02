T captions(NSDictionary *shot,NSArray *labels=nil){
 vector<unsigned char> pixels(W*H*4);
 auto space=CGColorSpaceCreateDeviceRGB();
 auto ctx=CGBitmapContextCreate(pixels.data(),W,H,8,W*4,space,uint32_t(kCGImageAlphaPremultipliedLast)|uint32_t(kCGBitmapByteOrder32Big));
 // Layout in 1280 x 720 points, rasterise glyph outlines on the native grid.
 const float scale=float(W)/1280.f;
 CGContextScaleCTM(ctx,scale,scale);
 constexpr float pageW=1280,pageH=720;
 auto fill=[&](F col){CGContextSetRGBFillColor(ctx,col.x,col.y,col.z,col.w);};
 auto rect=[&](float x,float y,float w,float h,F color){fill(color);CGContextFillRect(ctx,CGRectMake(x,pageH-y-h,w,h));};
 auto text=[&](NSString *label,float x,float y,float size,NSString*font,F color,float align=0,float tracking=0){
  auto face=CTFontCreateWithName((__bridge CFStringRef)font,size,nullptr);
  NSDictionary* attr=@{(__bridge NSString*)kCTFontAttributeName:(__bridge id)face,(__bridge NSString*)kCTForegroundColorFromContextAttributeName:@YES,(__bridge NSString*)kCTKernAttributeName:@(tracking)};
  auto str=[[NSAttributedString alloc] initWithString:label attributes:attr];auto line=CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)str);
  double width=CTLineGetTypographicBounds(line,nil,nil,nil);
  fill(color);CGContextSetTextPosition(ctx,x-align*width,pageH-y);CTLineDraw(line,ctx);CFRelease(line);CFRelease(face);return float(width);
 };
 F white={1,1,1,1},red={1,.11,.18,1},fog={.84,.91,.98,1};
 NSString *chn=@"PingFangSC-Semibold",*num=@"Menlo-Bold";
 // A permanent one-line, all-aircraft directory. The large caption lives
 // independently in the safest corner of the picture.
 int index=[shot[@"chapter"] intValue],frameID=[shot[@"index"] intValue];
 NSArray *menu=shot[@"menu"],*rail=shot[@"directory"];
 bool reveal=[shot[@"measure"] boolValue];
 rect(0,679,pageW,41,F{.017,.043,.086,.91});
 for(int j=0;j<rail.count;j++){
   float x=round(j*pageW/rail.count),w=round((j+1)*pageW/rail.count)-x;
   NSString *label=rail[j];bool chinese=NO;
   for(int k=0;k<label.length;k++)if([label characterAtIndex:k]>127)chinese=YES;
   if(j==index)rect(x,679,w,41,F{.81,.048,.128,.83});
   rect(x,679,1,41,F{1,1,1,.16});
   float size=chinese?([label length]>4?15.4:16.7):21;
   float length=text(label,x+w*.5,706,size,chinese?chn:@"DINCondensed-Bold",j==index?white:fog,.5,chinese?0:.42);
   if(length>w-4){NSLog(@"Too wide %@ %.1f",label,length);abort();}
 }
 if(![shot[@"silent"] boolValue]){
   bool right=[shot[@"side"] intValue]<0,high=[shot[@"high"] boolValue];
   float align=right?1:0, x=right?1227:53,y=high?92:580;
   if(shot[@"duo"]&&reveal)menu=@[@"翼展是野马的 7.84 倍",@"安-225 梦想号"];
   if(frameID==3)menu=@[@"安-225 的翼展是野马的几倍？",@"P-51D 野马"];
   float size=frameID==3?42:55;
   CGContextSaveGState(ctx);
   auto ink=CGColorCreateGenericRGB(.003,.014,.052,.62);
   CGContextSetShadowWithColor(ctx,CGSizeMake(0,-2*scale),5*scale,ink);
   CGColorRelease(ink);
   float w=text(menu[0],x,y,size,chn,white,align,.6);
   if(w>700)abort();
   float dx=right?-1:1;
   rect(x-(right?42:0),y+34,42,5,red);
   text(menu[1],x+dx*57,y+47,30,chn,F{.92,.96,1,1},align,.15);
   if(frameID==36||frameID==38){
     NSString *note=frameID==36?@"19.53 m  →  10.14 m":@"0°  →  5°  →  12.5°";
     text(note,x,y+85,21,num,fog,align,.2);
   }
   CGContextRestoreGState(ctx);
 }
 // The callout anchors use the projected position of the active port.
 for(NSDictionary *tag in labels){
   float x=[tag[@"x"] floatValue],y=[tag[@"y"] floatValue],sg=[tag[@"sg"] intValue];
   NSString *msg=tag[@"text"];
   float dx=x+sg*69,dy=y+54,w=25+22*msg.length;
   float left=dx-(sg<0?w:0);
   CGContextSaveGState(ctx);
   CGContextSetLineWidth(ctx,1.55);CGContextSetRGBStrokeColor(ctx,.035,.124,.205,.91);
   CGContextMoveToPoint(ctx,x,pageH-y);CGContextAddLineToPoint(ctx,x+sg*39,pageH-dy);
   CGContextAddLineToPoint(ctx,dx,pageH-dy);CGContextStrokePath(ctx);
   fill(F{.018,.056,.11,.92});CGContextFillEllipseInRect(ctx,CGRectMake(x-5,pageH-y-5,10,10));
   fill(F{.6,.95,1.,1});CGContextFillEllipseInRect(ctx,CGRectMake(x-2.6,pageH-y-2.6,5.2,5.2));
   rect(left,dy-18,w,36,F{.018,.061,.131,.85});
   text(msg,left+w*.5,dy+8,21,chn,white,.5,.45);
   CGContextRestoreGState(ctx);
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
