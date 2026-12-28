// Only the margins of the synchronized comparison. Source pixels stay native.
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let timings = CommandLine.arguments.dropFirst(2).map { Double($0)! }
let w = 1440, h = 192
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:4*w,space:space,
                    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
func ink(_ c:Int) -> CGColor {
    CGColor(colorSpace:space,components:[CGFloat((c>>16)&255)/255,CGFloat((c>>8)&255)/255,CGFloat(c&255)/255,1])!
}
func bar(_ x:Int,_ y:Int,_ width:Int,_ height:Int,_ color:Int){
    ctx.setFillColor(ink(color))
    ctx.fill(CGRect(x:x,y:y,width:width,height:height))
}
func text(_ s:String,_ x:Int,_ y:Int,_ face:String,_ size:CGFloat,_ color:Int,_ right:Bool=false){
    let style = [kCTFontAttributeName:CTFontCreateWithName(face as CFString,size,nil),kCTForegroundColorAttributeName:ink(color)] as CFDictionary
    let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil,s as CFString,style))
    let advance=CTLineGetTypographicBounds(line,nil,nil,nil)
    ctx.textPosition=CGPoint(x:CGFloat(x)-(right ? CGFloat(advance):0),y:CGFloat(y))
    CTLineDraw(line,ctx)
}
let title="PingFangSC-Semibold",body="PingFangSC-Regular",num="Menlo-Bold"
let gold=0xffce8d, mint=0x75eed1, white=0xf1f6ff, muted=0x9aafc4
let names=["一级绕飞","二级穿云","塔臂回收"]
let focus=["钢板焊缝与反光","隔热瓦与云雾边缘","塔臂遮挡与尾焰"]
for frame in 0..<360 {
    autoreleasepool {
        let n=frame/120, f=[1260,2430,2700][n]+frame%120
        let a=timings[n*2],b=timings[n*2+1]
        bar(0,0,w,h,0x0b121d)
        for i in 0...1 {
            let x=i*720, accent=i==0 ? gold:mint
            bar(x,84,720,4,accent)
            text(i==0 ? "A":"B",x+29,133,num,38,accent)
            text(i==0 ? "原版路径追踪":"实时混合光追",x+76,133,title,36,white)
            text(i==0 ? "v001.12   /   Metal":"v001.13   /   Metal + MetalFX",x+78,101,"Menlo",19,muted)
            let t=i==0 ? String(format:"%.3f",a/1000) : String(format:"%.2f",b)
            text(t,x+585,127,num,36,accent,true)
            text(i==0 ? "秒/帧":"毫秒/帧",x+692,130,body,23,white,true)
        }
        bar(719,113,2,53,0x293648)
        text("0\(n+1)",28,32,num,28,mint)
        text(names[n],88,30,title,30,white)
        text(focus[n],239,31,body,25,muted)
        text(String(format:"%05.2f s    f%04d",Double(f)/60,f),716,32,"Menlo",25,white)
        text("平均单帧提速",1226,32,body,23,muted,true)
        text(String(format:"%.1f×",a/b),1410,29,num,33,mint,true)
        for j in 0...2 {
            let start=481*j
            bar(start,0,478,5,0x293849)
            let active=max(0,min(120,frame-120*j+1))
            bar(start,0,478*active/120,5,0x66d9bd)
        }
        let url=root.appendingPathComponent(String(format:"margin-%03d.png",frame))
        let file=CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil)!
        CGImageDestinationAddImage(file,ctx.makeImage()!,nil)
        precondition(CGImageDestinationFinalize(file))
    }
}
