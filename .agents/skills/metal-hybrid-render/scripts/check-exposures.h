#pragma once
#import "../assets/MetalExposure.h"
#include <array>
#include <cstring>

// Tiny linear fixtures, independent of every project's editorial timeline.
// Use a non-tile-sized target to catch dispatch assumptions.
static bool checkExposures(id<MTLDevice> d,id<MTLLibrary> lib,id<MTLCommandQueue> queue) {
    using Plan=hybrid::Exposure;
    auto fast=Plan::fast(.4f),slow=Plan::slow(16,.4f);
    if (fast.samples!=1 || fast.offset(0)!=0 || slow.guideIndex()!=8 ||
        slow.offset(0,true)!=0 || slow.offset(0)>=0 || slow.offset(15)<=0) throw std::runtime_error("Offset, guide index or cut clamp failed");
    double sumTime=0;
    for(unsigned i=0;i<slow.samples;++i)sumTime+=slow.offset(i);
    if(std::abs(sumTime)>1.e-7)throw std::runtime_error("Exposure is not centred");
    bool rejected=false;
    try { (void)Plan::slow(1); } catch(const std::invalid_argument &) { rejected=true; }
    if(!rejected)throw std::runtime_error("Single-sample slow plan accepted");
    auto pipeline=[&](Plan plan) {
        NSError *err=nil;
        auto name=[NSString stringWithUTF8String:plan.kernel()];
        auto state=[d newComputePipelineStateWithFunction:[lib newFunctionWithName:name] error:&err];
        if(!state)throw std::runtime_error(err.localizedDescription.UTF8String);
        return state;
    };
    auto velocity=pipeline(fast),integrate=pipeline(slow);
    constexpr int w=47,h=13,n=w*h,c=(h/2)*w+w/2;
    auto image=[&](MTLPixelFormat format) {
        auto desc=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
        desc.storageMode=MTLStorageModeShared;
        desc.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite;
        auto t=[d newTextureWithDescriptor:desc];
        if(!t)throw std::runtime_error("Exposure probe texture unavailable");
        return t;
    };
    using Pixel=std::array<_Float16,4>;
    std::array<Pixel,n> pixels{},result{};
    std::array<std::array<_Float16,2>,n> mv{};
    std::array<float,n> z{};
    auto input=image(MTLPixelFormatRGBA16Float),out=image(MTLPixelFormatRGBA16Float);
    auto depth=image(MTLPixelFormatR32Float),motion=image(MTLPixelFormatRG16Float);
    auto region=MTLRegionMake2D(0,0,w,h);
    auto upload=[&](id<MTLTexture> dst, const auto &a) {
        [dst replaceRegion:region mipmapLevel:0 withBytes:a.data() bytesPerRow:w*sizeof(a[0])];
    };
    auto finish=[&](id<MTLCommandBuffer> cmd) {
        [cmd commit];[cmd waitUntilCompleted];
        if(cmd.error)throw std::runtime_error(cmd.error.localizedDescription.UTF8String);
        [out getBytes:result.data() bytesPerRow:w*sizeof(Pixel) fromRegion:region mipmapLevel:0];
    };
    auto shutter=[&](bool reset,Plan plan) {
        upload(input,pixels);upload(motion,mv);upload(depth,z);
        auto cmd=[queue commandBuffer];auto e=[cmd computeCommandEncoder];
        [e setComputePipelineState:velocity];
        plan.motion(e,input,motion,depth,out,simd_make_float2(.25f,-.25f),reset);
        [e endEncoding];finish(cmd);
    };
    for(int i=0;i<n;i++){pixels[i]={0,0,0,1};mv[i]={20,0};z[i]=.016f;}
    pixels[c]={4,2,1,1};
    shutter(true,fast);
    if(std::memcmp(result.data(),pixels.data(),sizeof(pixels)))throw std::runtime_error("Cut reset altered sharp pixels");
    shutter(false,Plan::fast(0));
    if(std::memcmp(result.data(),pixels.data(),sizeof(pixels)))throw std::runtime_error("Zero shutter altered sharp pixels");
    shutter(false,fast);
    if(!(result[c][0]>.01f&&result[c][0]<3.9f&&result[c-2][0]>.01f&&
       result[c+2][0]>.01f&&result[c+w][0]==0&&result[c+9][0]==0))throw std::runtime_error("Bright impulse did not spread horizontally");
    // Foreground light moving differently must not contaminate a rear surface.
    z[c]=.048f;mv[c]={-20,0};
    shutter(false,fast);
    for(int i=2;i<=5;++i){
        if(result[c-i][0]>.0005f||result[c+i][0]>.0005f)
            throw std::runtime_error("Opposite-moving nearer object leaked into a distant surface");
    }
    z[c]=.016f;
    mv.fill({0,-20});
    shutter(false,fast);
    if(!(result[c-2*w][0]>.01f&&result[c+2*w][0]>.01f&&result[c+1][0]==0))
        throw std::runtime_error("Bright impulse did not spread vertically");
    bool invalid=false;
    try{slow.motion(nil,nil,nil,nil,nil,simd_make_float2(0,0),false);}
    catch(const std::logic_error &){invalid=true;}
    if(!invalid)throw std::runtime_error("Integrated exposure accepted double blur");
    auto bright=image(MTLPixelFormatRGBA16Float),dark=image(MTLPixelFormatRGBA16Float);
    auto sum=image(MTLPixelFormatRGBA32Float);
    pixels.fill({2,1,0,1});upload(bright,pixels);
    pixels.fill({0,0,4,1});upload(dark,pixels);
    auto cmd=[queue commandBuffer];
    // Two complete intervals share a scratch image, so stale sums are detectable.
    for(int frame=0;frame<2;++frame)for(unsigned i=0;i<slow.samples;++i){
        auto e=[cmd computeCommandEncoder];[e setComputePipelineState:integrate];
        slow.integrate(e,i,(frame==0||i<4)?bright:dark,sum,out);[e endEncoding];
    }
    finish(cmd);
    for(auto rgb:result)if(rgb[0]!=.5f||rgb[1]!=.25f||rgb[2]!=3.f||rgb[3]!=1.f)throw std::runtime_error("Incorrect FP32 average or stale sum");
    return true;
}
