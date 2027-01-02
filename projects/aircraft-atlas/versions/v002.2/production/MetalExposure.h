#pragma once
// One plan per shot. No implicit mode downgrade or frame interpolation.
// Copy MetalShutter.metal for fast, MetalExposure.metal for slow.
#import <Metal/Metal.h>
#import <simd/simd.h>
#include <algorithm>
#include <cmath>
#include <stdexcept>

namespace hybrid {
struct Exposure {
    enum class Mode { fast, slow };
    const Mode mode;
    const unsigned samples;
    const float fraction;

    static Exposure fast(float fraction=.4f) { return {Mode::fast,1,fraction}; }
    static Exposure slow(unsigned count=16,float fraction=.4f) { return {Mode::slow,count,fraction}; }

    // Unit = output frame. Never sample the previous shot on the cut.
    // The shot-local evaluator also needs to clamp at its own end.
    double offset(unsigned i, bool firstInShot=false) const {
        if (i>=samples) throw std::out_of_range("Invalid shutter index");
        double t=((i+.5)/samples-.5)*fraction;
        return firstInShot ? std::max(t,0.) : t;
    }
    unsigned guideIndex() const { return samples/2; }
    const char *kernel() const { return mode==Mode::fast ? "motionShutter":"integrateExposure"; }

    using Image=id<MTLTexture>;
    using Encoder=id<MTLComputeCommandEncoder>;
    // Set the appropriate compute pipeline before calling. Each method
    // binds constants/textures and dispatches. End the encoder afterwards.
    void motion(Encoder e, Image sharp, Image velocity, Image reverseZ,
                Image out, simd_float2 shift, bool reset) const {
        if (mode!=Mode::fast) throw std::logic_error("No velocity blur after integrated exposure");
        check(e,sharp,velocity,reverseZ,out);
        if (velocity.pixelFormat!=MTLPixelFormatRG16Float || reverseZ.pixelFormat!=MTLPixelFormatR32Float)
            throw std::invalid_argument("Expected RG16Float pixel motion and R32Float reverse depth");
        simd_float4 cfg={shift.x,shift.y,fraction,reset?1.f:0.f};
        [e setBytes:&cfg length:sizeof(cfg) atIndex:0];
        [e setTexture:sharp atIndex:0]; [e setTexture:velocity atIndex:1];
        [e setTexture:reverseZ atIndex:2]; [e setTexture:out atIndex:3];
        dispatch(e,sharp);
    }
    void integrate(Encoder e,unsigned i,Image scene,Image sum,Image mean) const {
        if (mode!=Mode::slow) throw std::logic_error("No multisampling on velocity path");
        if (i>=samples) throw std::out_of_range("Invalid shutter index");
        check(e,scene,sum,sum,mean);
        if (sum.pixelFormat!=MTLPixelFormatRGBA32Float)
            throw std::invalid_argument("Expected RGBA32Float accumulation");
        simd_uint2 pass={i,samples};
        [e setBytes:&pass length:sizeof(pass) atIndex:0];
        [e setTexture:scene atIndex:0]; [e setTexture:sum atIndex:1]; [e setTexture:mean atIndex:2];
        dispatch(e,scene);
    }
private:
    Exposure(Mode m,unsigned n,float f):mode(m),samples(n),fraction(f) {
        if (!(f>=0.f&&f<=1.f) || (m==Mode::slow && (n<2||f==0.f)))
            throw std::invalid_argument("Invalid shutter plan");
    }
    static void check(Encoder e,Image src,Image a,Image b,Image out) {
        if (!e||!src||!a||!b||!out||src==out||src==a||src==b||a==out||b==out||
            src.pixelFormat!=MTLPixelFormatRGBA16Float||out.pixelFormat!=MTLPixelFormatRGBA16Float)
            throw std::invalid_argument("Invalid exposure resources");
        for (Image t : {src,a,b,out}) {
            if (t.textureType!=MTLTextureType2D||t.width!=src.width||t.height!=src.height)
                throw std::invalid_argument("Expected matched, resolved 2D textures");
        }
    }
    static void dispatch(Encoder e,Image img) {
        [e dispatchThreads:MTLSizeMake(img.width,img.height,1) threadsPerThreadgroup:MTLSizeMake(8,8,1)];
    }
};
} // namespace hybrid
