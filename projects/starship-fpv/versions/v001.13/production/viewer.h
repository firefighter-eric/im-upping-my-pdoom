#pragma once
// Native comparison deck. Only the left side of the wipe is pre-decoded.
// A fixed 60 Hz source step keeps the two halves on exactly the same frame.
// Slow devices display each frame in order instead of inventing frames.
static int sourceAt(int i){return chapters.at(i/120)+i%120;}
static NSColor *ink(unsigned color){
    return [NSColor colorWithSRGBRed:CGFloat(color>>16)/255.
                               green:CGFloat((color>>8)&255)/255.
                                blue:CGFloat(color&255)/255. alpha:1.];
}
static void label(NSString *text,double x,double y,double width,CGFloat size,
                  unsigned color,int align=0,bool emphasis=false){
    auto f=[NSFont monospacedDigitSystemFontOfSize:size weight:emphasis?NSFontWeightSemibold:NSFontWeightRegular];
    auto attrs=@{NSFontAttributeName:f,NSForegroundColorAttributeName:ink(color)};
    auto w=[text sizeWithAttributes:attrs].width;
    [text drawAtPoint:NSMakePoint(x+(width-w)*.5*align,y) withAttributes:attrs];
}
static void bar(double x,double y,double w,double h,double radius,unsigned color){
    [ink(color) setFill];
    [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x,y,w,h) xRadius:radius yRadius:radius] fill];
}
static constexpr int footer=112,header=64;
@interface ChaseDeck : NSView{
@public
    int frameNumber,internalWidth;
    double split,actual,gpu;
    bool playing,hasImage;
}
@end
@implementation ChaseDeck
- (void)drawRect:(NSRect)dirty {
    double w=self.bounds.size.width,top=self.bounds.size.height-header;
    [ink(0x10151c) setFill]; NSRectFill(self.bounds);
    label(@"追焰",16,top+34,68,17,0xf1f5fc,0,true);
    label(@"FLIGHT 16",62,top+36,100,11,0x98acc1,0,true);
    NSString *perf=actual>0?[NSString stringWithFormat:@"%.1f fps   ·   GPU %.1f ms",actual,gpu]:@"载入三维场景";
    label(perf,0,top+35,w-16,12,0x91ebd1,2,true);
    label(split>0?@"A   原版路径追踪":@"B   实时混合光追",16,top+8,175,12,split>0?0xffcf98:0x89ead2,0,true);
    NSString *preset=internalWidth==720?@"B   MetalFX   ·   原生 720":@"B   MetalFX   ·   540 → 720";
    label(split<1?preset:@"v001.12   A",0,top+8,w-16,12,split<1?0x89ead2:0xffcf98,2,true);
    double tile=(w-40)/3;
    NSArray *names=@[@"1　一级近景",@"2　二级穿云",@"3　塔臂回收"];
    for(int i=0;i<3;i++){
        bool active=i==frameNumber/120;
        double x=14+i*(tile+6);
        bar(x,74,tile,27,7,active?0x214b48:0x202b37);
        label(names[i],x,79,tile,12,active?0xa8f9de:0xc4d0db,1,true);
    }
    label(playing?@"Ⅱ":@"▶",12,45,19,13,0xe6f4fc,1,true);
    label([NSString stringWithFormat:@"%05.2f s   ·   f%d",sourceAt(frameNumber)/60.,sourceAt(frameNumber)],
          35,45,152,12,0xd2dfea,0,true);
    label(@"A 原版    C 对照    B 新版",0,45,w-14,11.5,0xafd4dc,2);
    double q=frameNumber/359.;
    bar(16,33,w-32,3,1.5,0x2c3a4a);
    bar(16,33,(w-32)*q,3,1.5,0x77ddc4);
    bar(12+(w-32)*q,30.5,8,8,4,0xbcfff3);
    label(@"拖动比较    ·    空格暂停    ·    ← → 逐帧    ·    D 切换画质",0,7,w,w>354?11.5:10.,0x9caec0,1);
}
@end

static int viewer(int iw,string cache,string shader,string folder,int smokeFrames){
    NSApplication *app=[NSApplication sharedApplication];
    [app setActivationPolicy:NSApplicationActivationPolicyRegular];
    [app finishLaunching];
    double fit=std::min(480.,std::floor((NSScreen.mainScreen.visibleFrame.size.height-header-footer-56)*9./16.));
    double w=std::max(304.,fit),h=round(w*16./9.);
    auto win=[[NSWindow alloc] initWithContentRect:NSMakeRect(0,0,w,h+header+footer)
        styleMask:NSWindowStyleMaskTitled|NSWindowStyleMaskClosable|NSWindowStyleMaskMiniaturizable
        backing:NSBackingStoreBuffered defer:NO];
    win.releasedWhenClosed=NO;
    win.appearance=[NSAppearance appearanceNamed:NSAppearanceNameDarkAqua];
    win.title=@"追焰  ·  光追对照";
    auto deck=[[ChaseDeck alloc] initWithFrame:NSMakeRect(0,0,w,h+header+footer)];
    deck.wantsLayer=YES;
    deck->split=.50;deck->playing=true;deck->internalWidth=iw;
    win.contentView=deck;
    [win center];
    [app activate];
    [win makeKeyAndOrderFront:nil];
    [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.06]];
    [win displayIfNeeded];
    Film film(iw,cache,shader);
    auto layer=[CAMetalLayer layer];
    layer.device=film.device;
    layer.pixelFormat=MTLPixelFormatBGRA8Unorm;
    layer.framebufferOnly=YES;
    layer.frame=CGRectMake(0,footer,w,h);
    layer.drawableSize=CGSizeMake(film.width,film.height);
    auto colorSpace=CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    layer.colorspace=colorSpace;
    CGColorSpaceRelease(colorSpace);
    layer.actions=@{@"contents":[NSNull null],@"bounds":[NSNull null]};
    [deck.layer addSublayer:layer];
    [win displayIfNeeded];
    [CATransaction flush];
    auto data=[NSData dataWithContentsOfFile:@((folder+"/original.rgba").c_str())
                                      options:NSDataReadingMappedAlways error:nil];
    const size_t bytes=film.width*film.height*4;
    if(data.length!=bytes*360)fail(@"Could not load synchronized reference frames");
    film.reference=film.image(MTLPixelFormatRGBA8Unorm,MTLTextureUsageShaderRead,film.width,film.height,true);
    auto stats=Clock::now(),nextTick=stats;
    auto presented=make_shared<vector<atomic<double>>>(max(1,smokeFrames));
    int count=0,shown=0,drag=0,captured=-1;
    double times=0,totalGPU=0;
    bool redraw=true;
    double lastSplit=-1;
    while(win.isVisible || win.isMiniaturized)@autoreleasepool{
        bool advance=deck->playing && deck->hasImage;
        int &f=deck->frameNumber;
        for(;;){
            auto event=[app nextEventMatchingMask:NSEventMaskAny untilDate:[NSDate distantPast]
                                           inMode:NSDefaultRunLoopMode dequeue:YES];
            if(!event)break;
            if(event.type==NSEventTypeKeyDown){
                NSString *key=event.charactersIgnoringModifiers.lowercaseString;
                if(event.keyCode==53 || [key isEqual:@"q"] ||
                   ((event.modifierFlags&NSEventModifierFlagCommand) && [key isEqual:@"w"]))return 0;
                if(event.keyCode==49){deck->playing=!deck->playing;advance=false;}
                if([key isEqual:@"a"])deck->split=1;
                if([key isEqual:@"b"])deck->split=0;
                if([key isEqual:@"c"])deck->split=.5;
                if([key isEqual:@"d"] && !event.isARepeat){
                    deck->internalWidth=deck->internalWidth==720?540:720;
                    deck->actual=0;
                    film.iw=deck->internalWidth;
                    film.ih=film.iw*16/9;
                    film.setup();
                    film.last=-1;
                    advance=false;
                }
                if(event.keyCode==123 || event.keyCode==124){
                    deck->playing=advance=false;
                    f=(f+360+(event.keyCode==123?-1:1))%360;
                }
                if([key integerValue]>=1 && [key integerValue]<=3){
                    f=(int([key integerValue])-1)*120;
                    advance=false;
                }
                redraw=true;
                continue;
            }
            if(event.type==NSEventTypeLeftMouseDown || event.type==NSEventTypeLeftMouseDragged){
                auto p=[deck convertPoint:event.locationInWindow fromView:nil];
                if(event.type==NSEventTypeLeftMouseDown){
                    drag=0;
                    if(p.y>=footer && p.y<footer+h)drag=1;
                    else if(p.y>=23 && p.y<44)drag=2;
                    else if(p.y>=74 && p.y<=101){
                        f=120*clamp(int((p.x-14)/((w-22)/3)),0,2);advance=false;
                    }else if(p.y>=44 && p.y<74){
                        if(p.x<50){deck->playing=!deck->playing;advance=false;}
                        else if(p.x>w-151)deck->split=p.x>w-58?0:p.x>w-105?.5:1;
                    }
                }
                if(drag==1)deck->split=clamp(p.x/w,0.,1.);
                if(drag==2){
                    f=clamp(int(round((p.x-16)/(w-32)*359)),0,359);
                    deck->playing=advance=false;
                }
                redraw=true;
                if(p.y<=footer+h && p.y>=0)continue;
            }
            if(event.type==NSEventTypeLeftMouseUp)drag=0;
            [app sendEvent:event];
        }
        bool hidden=!smokeFrames && deck->hasImage && !(win.occlusionState&NSWindowOcclusionStateVisible);
        if(win.isMiniaturized || hidden || (!deck->playing && !redraw)){
            [app updateWindows];
            [CATransaction flush];
            nextTick=stats=Clock::now();count=0;times=0;
            [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:hidden?.08:.012]];
            continue;
        }
        if(!win.isVisible)break;
        if(advance)f=(f+1)%360;
        const int source=sourceAt(f);
        bool needsFrame=source!=film.last;
        // Rebuild temporal history on a seek, including single-step backwards.
        if(needsFrame && source!=film.last+1){
            film.last=-1;
            // Scrubbing gets the full production lookback. Hard cuts in live
            // playback reset history immediately without blocking a display tick.
            if(!advance || !deck->hasImage){
                for(int i=source-preroll;i<source;i++)@autoreleasepool{film.render(i,nullptr);}
                nextTick=stats=Clock::now();count=0;times=0;
            }
        }
        film.divider=float(deck->split);
        if(deck->split>0 && captured!=f){
            const auto *src=static_cast<const uint8_t *>(data.bytes)+size_t(f)*bytes;
            [film.reference replaceRegion:MTLRegionMake2D(0,0,film.width,film.height) mipmapLevel:0
                withBytes:src bytesPerRow:film.width*4];
            captured=f;
        }
        id<CAMetalDrawable> drawable=[layer nextDrawable];
        if(!drawable)continue;
        if(drawable.texture.width!=film.width || drawable.texture.height!=film.height)
            fail(@"Unexpected drawable size");
        if(needsFrame){
            if(smokeFrames>0){
                int index=shown;
                [drawable addPresentedHandler:^(id<MTLDrawable> token){
                    presented->at(index).store(token.presentedTime);
                }];
            }
            double cost=Film::finish(film.submit(source,drawable));
            times+=cost;
            totalGPU+=cost;
            count++;shown++;
        }else if(lastSplit!=deck->split){
            auto cmd=[film.queue commandBuffer];
            film.present(cmd,drawable);[cmd commit];Film::finish(cmd);
        }
        lastSplit=deck->split;
        deck->hasImage=true;
        redraw=false;
        if(seconds(stats)>.45 && count){
            deck->actual=count/seconds(stats);
            deck->gpu=times/count;
            stats=Clock::now();count=0;times=0;
        }
        deck.needsDisplay=YES;
        [app updateWindows];
        // A custom event pump must commit the layer tree explicitly, even
        // on an idle desktop where no input event drains the run loop.
        [CATransaction flush];
        if(smokeFrames>0 && shown>=smokeFrames){
            fprintf(stderr,"window visible %d, active %d, unoccluded %d; layer %.0f by %.0f\n",
                    int(win.isVisible),int(app.isActive),int((win.occlusionState & NSWindowOcclusionStateVisible)!=0),
                    layer.frame.size.width,layer.frame.size.height);
            auto wait=Clock::now();
            while(presented->at(shown-1).load()<=0 && seconds(wait)<.4)
                [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:.01]];
            int displayed=0;
            double first=0,last=0;
            for(auto &sample:*presented){
                double t=sample.load();
                if(t<=0)continue;
                if(!displayed)first=t;
                last=t;
                displayed++;
            }
            printf("{\"input_width\":%d,\"submitted\":%d,\"shown\":%d,\"interval_s\":%.6f,"
                   "\"presented_fps\":%.4f,\"mean_gpu_ms\":%.6f,\"last_source\":%d}\n",
                   film.iw,shown,displayed,last-first,last>first?(displayed-1)/(last-first):0,
                   totalGPU/shown,source);
            fprintf(stderr,"CAMetalLayer: submitted %d frames (last f%d), %.2f fps, %.2f ms GPU\n",
                    shown,source,deck->actual,deck->gpu);
            [win orderOut:nil];
            return 0;
        }
        // Absolute deadlines do not accumulate the scheduler's sleep overshoot.
        nextTick+=chrono::nanoseconds(16666667);
        if(seconds(nextTick)>.034)nextTick=Clock::now();
        this_thread::sleep_until(nextTick);
    }
    return 0;
}
