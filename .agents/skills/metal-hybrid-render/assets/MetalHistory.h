#pragma once
// Native-resolution denoising. Derived from starship-fpv v001.13–15.
// A caller supplies the scene, transforms, and GPU-generated guides. Each
// independent viewport owns its own history. UI is composited afterwards.
#import <Metal/Metal.h>
#import <MetalFX/MetalFX.h>
#import <simd/simd.h>
#include <stdexcept>
#include <cstdint>
namespace hybrid {
struct History {
 using Texture=id<MTLTexture>;
 id<MTLFXTemporalDenoisedScaler> fx=nil;
 int width=0,height=0;
 int64_t lastFrame=-2,lastCut=-1;
 bool initialized=false;
 static bool supported(id<MTLDevice> d){
  return d && [MTLFXTemporalDenoisedScalerDescriptor supportsDevice:d];
 }
 void prepare(id<MTLDevice> d,int w,int h){
  if(!supported(d)||w<1||h<1)throw std::runtime_error("MetalFX temporal denoising unavailable");
  width=w;height=h;initialized=false;
  auto desc=[MTLFXTemporalDenoisedScalerDescriptor new];
  desc.inputWidth=w;desc.inputHeight=h;desc.outputWidth=w;desc.outputHeight=h;
  desc.colorTextureFormat=desc.outputTextureFormat=MTLPixelFormatRGBA16Float;
  desc.depthTextureFormat=MTLPixelFormatR32Float;
  desc.motionTextureFormat=MTLPixelFormatRG16Float;
  desc.normalTextureFormat=desc.diffuseAlbedoTextureFormat=desc.specularAlbedoTextureFormat=MTLPixelFormatRGBA16Float;
  desc.roughnessTextureFormat=MTLPixelFormatR16Float;
  desc.specularHitDistanceTextureEnabled=YES;desc.specularHitDistanceTextureFormat=MTLPixelFormatR16Float;
  desc.reactiveMaskTextureEnabled=YES;desc.reactiveMaskTextureFormat=MTLPixelFormatR8Unorm;
  desc.denoiseStrengthMaskTextureEnabled=YES;desc.denoiseStrengthMaskTextureFormat=MTLPixelFormatR8Unorm;
  desc.autoExposureEnabled=NO;desc.requiresSynchronousInitialization=YES;
  fx=[desc newTemporalDenoisedScalerWithDevice:d];
  if(!fx)throw std::runtime_error("MetalFX rejected dimensions or format");
  fx.preExposure=1;fx.motionVectorScaleX=1;fx.motionVectorScaleY=1;
  fx.depthReversed=YES;
  auto image=[&](MTLPixelFormat format,MTLTextureUsage usage){
   auto td=[MTLTextureDescriptor texture2DDescriptorWithPixelFormat:format width:w height:h mipmapped:NO];
   td.usage=MTLTextureUsageShaderRead|MTLTextureUsageShaderWrite|usage;td.storageMode=MTLStorageModePrivate;
   auto tex=[d newTextureWithDescriptor:td];
   if(!tex)throw std::runtime_error("GPU texture allocation failed");
   return tex;
  };
  fx.colorTexture=image(desc.colorTextureFormat,fx.colorTextureUsage);
  fx.depthTexture=image(desc.depthTextureFormat,fx.depthTextureUsage);
  fx.motionTexture=image(desc.motionTextureFormat,fx.motionTextureUsage);
  fx.normalTexture=image(desc.normalTextureFormat,fx.normalTextureUsage);
  fx.roughnessTexture=image(desc.roughnessTextureFormat,fx.roughnessTextureUsage);
  fx.diffuseAlbedoTexture=image(desc.diffuseAlbedoTextureFormat,fx.diffuseAlbedoTextureUsage);
  fx.specularAlbedoTexture=image(desc.specularAlbedoTextureFormat,fx.specularAlbedoTextureUsage);
  fx.specularHitDistanceTexture=image(desc.specularHitDistanceTextureFormat,fx.specularHitDistanceTextureUsage);
  fx.reactiveMaskTexture=image(desc.reactiveMaskTextureFormat,fx.reactiveMaskTextureUsage);
  fx.denoiseStrengthMaskTexture=image(desc.denoiseStrengthMaskTextureFormat,fx.denoiseStrengthMaskTextureUsage);
  fx.outputTexture=image(desc.outputTextureFormat,fx.outputTextureUsage);
 }
 // Start a shot with the current pose, never the pose across an edit.
 bool discontinuity(int64_t frame,int64_t cut) const {
  return !initialized||lastCut!=cut||frame!=lastFrame+1;
 }
 void invalidate(){initialized=false;}
 void bindOutputs(id<MTLComputeCommandEncoder> e,NSUInteger first) const {
  Texture textures[]={fx.colorTexture,fx.depthTexture,fx.motionTexture,fx.normalTexture,
   fx.roughnessTexture,fx.diffuseAlbedoTexture,fx.specularAlbedoTexture,fx.specularHitDistanceTexture,
   fx.reactiveMaskTexture,fx.denoiseStrengthMaskTexture};
  for(NSUInteger k=0;k<10;k++)[e setTexture:textures[k] atIndex:first+k];
 }
 // worldToView is +Z forward, projection uses infinite reversed depth.
 // jitterPixels describes raster shift in image pixels (+x right, +y down).
 Texture encode(id<MTLCommandBuffer> cmd,int64_t frame,int64_t cut,simd_float4x4 worldToView,
                simd_float4x4 stableProjection,simd_float2 jitterPixels,bool forceReset=false){
  if(!fx||!cmd)throw std::runtime_error("Uninitialised MetalFX encoder");
  fx.worldToViewMatrix=worldToView;fx.viewToClipMatrix=stableProjection;
  fx.jitterOffsetX=jitterPixels.x;fx.jitterOffsetY=jitterPixels.y;
  fx.shouldResetHistory=forceReset||discontinuity(frame,cut);
  [fx encodeToCommandBuffer:cmd];
  lastFrame=frame;lastCut=cut;initialized=true;
  return fx.outputTexture;
 }
};
}
