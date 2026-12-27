// Labels for the comparison only. Both pictures retain their full gate.
import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers
let root = URL(fileURLWithPath: CommandLine.arguments[1])
let width = 1440, height = 96
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let canvas = CGContext(data:nil, width:width, height:height, bitsPerComponent:8, bytesPerRow:4*width,
    space:space, bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
func ink(_ rgb:Int) -> CGColor {
    let components = [CGFloat((rgb>>16)&255)/255,CGFloat((rgb>>8)&255)/255,CGFloat(rgb&255)/255,1]
    return CGColor(colorSpace:space,components:components)!
}
func text(_ words:String, _ x:Int, _ y:Int, _ face:String, _ size:CGFloat, _ color:Int, end:Bool=false){
    let style=[kCTFontAttributeName:CTFontCreateWithName(face as CFString,size,nil),kCTForegroundColorAttributeName:ink(color)] as CFDictionary
    let line=CTLineCreateWithAttributedString(CFAttributedStringCreate(nil,words as CFString,style))
    let advance=CTLineGetTypographicBounds(line,nil,nil,nil)
    canvas.textPosition=CGPoint(x:CGFloat(x)-(end ? CGFloat(advance):0),y:CGFloat(y))
    CTLineDraw(line,canvas)
}
canvas.setFillColor(ink(0x0b1420))
canvas.fill(CGRect(x:0,y:0,width:width,height:height))
for n in 0...1 {
    let x=n*720
    let fg=n==0 ? 0xf1bb8a : 0x7cded3
    canvas.setFillColor(ink(fg))
    canvas.fill(CGRect(x:x,y:0,width:720,height:4))
    text(n==0 ? "v001.9":"v001.10",x+30,38,"Menlo-Bold",26,fg)
    text(n==0 ? "双塔同框":"穿云逐焰",x+178,35,"PingFangSC-Semibold",35,0xf2f6fa)
    text(n==0 ? "前版 · 按动作对齐":"新版 · 原速",x+689,39,"PingFangSC-Regular",25,0xbbcadb,end:true)
}
let out=root.appendingPathComponent("versions.png")
let dst=CGImageDestinationCreateWithURL(out as CFURL,UTType.png.identifier as CFString,1,nil)!
CGImageDestinationAddImage(dst,canvas.makeImage()!,nil)
precondition(CGImageDestinationFinalize(dst))
