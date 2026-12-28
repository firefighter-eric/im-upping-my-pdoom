// Read decoded RGB bytes exactly, then add text in the surrounding margin.
import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

let args = CommandLine.arguments
let local = URL(fileURLWithPath:args[1])
let target = URL(fileURLWithPath:args[2])
let space = CGColorSpace(name:CGColorSpace.sRGB)!
let cropW=448, cropH=248, gutter=10, left=28, w=1420, h=1428
let bitmap = CGContext(data:nil,width:w,height:h,bitsPerComponent:8,bytesPerRow:w*4,space:space,
    bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue)!
func ink(_ n:Int) -> CGColor {
    CGColor(colorSpace:space,components:[CGFloat(n>>16)/255, CGFloat((n>>8)&255)/255,CGFloat(n&255)/255,1])!
}
func line(_ s:String,_ x:Int,_ pos:Int,_ font:String,_ size:CGFloat,_ c:Int,_ align:Bool=false) {
    let attr=[kCTFontAttributeName:CTFontCreateWithName(font as CFString,size,nil),kCTForegroundColorAttributeName:ink(c)] as CFDictionary
    let run=CTLineCreateWithAttributedString(CFAttributedStringCreate(nil,s as CFString,attr))
    bitmap.textPosition=CGPoint(x:CGFloat(x)-(align ? CTLineGetTypographicBounds(run,nil,nil,nil):0),y:CGFloat(h-pos))
    CTLineDraw(run,bitmap)
}
func rect(_ x:Int,_ y:Int,_ width:Int,_ height:Int,_ color:Int) {
    bitmap.setFillColor(ink(color))
    bitmap.fill(CGRect(x:x,y:h-y-height,width:width,height:height))
}
let body="PingFangSC-Regular", title="PingFangSC-Semibold", num="Menlo-Bold"
let grey=0xaabcd3,white=0xf1f7ff, accents=[0xffce8d,0x75eed1,0xa4bdff]
rect(0,0,w,h,0x0b121d)
line("追焰   /   三档画质对照",left,53,title,34,white)
line("M5 PRO    /    720 × 1280    /    60 FPS", w-left,49,num,20,grey,true)
let labels=["原版路径追踪","混合光追 · 原生","混合光追 · 性能"]
let notes=["逐帧路径追踪","原生 720 × 1280","540 × 960 重建"]
for i in 0...2 {
    let x=left+i*(cropW+gutter)
    rect(x,87,cropW,3,accents[i])
    line(["A","B","C"][i],x,129,num,25,accents[i])
    line(labels[i],x+33,129,title,24,white)
    line(args[i+3]+" ms",x+cropW,129,num,21,accents[i],true)
}
let captions=["一级钢板的焊缝和高光","二级迎光面的隔热瓦","塔顶栏杆与交叉支撑","发动机尾焰与海面"]
for row in 0..<4 {
    let top=194+row*302
    let frame=Int(args[row+6])!
    line(captions[row],left,top-14,title,21,white)
    line(String(format:"%05.2f s    f%04d",Double(frame)/60,frame),w-left,top-14,"Menlo",19,grey,true)
    for col in 0..<3 {
        let src=local.appendingPathComponent("\(row)-\(col).rgba")
        let data=try! Data(contentsOf:src)
        precondition(data.count==cropW*cropH*4)
        let p=CGDataProvider(data:data as CFData)!
        let pixel=CGImage(width:cropW,height:cropH,bitsPerComponent:8,bitsPerPixel:32,bytesPerRow:cropW*4,
             space:space,bitmapInfo:CGBitmapInfo(rawValue:CGImageAlphaInfo.noneSkipLast.rawValue),provider:p,
             decode:nil,shouldInterpolate:false,intent:.defaultIntent)!
        bitmap.interpolationQuality = .none
        bitmap.draw(pixel,in:CGRect(x:left+col*(cropW+gutter),y:h-top-cropH,width:cropW,height:cropH))
    }
}
line("各列对应同一帧、同一区域，按原始像素截取。数字为 360 帧平均耗时，含画面读回。",left,h-32,body,20,grey)
line("C    540 × 960   →   720 × 1280",w-left,h-32,num,19,accents[2],true)
let dst=CGImageDestinationCreateWithURL(target as CFURL,UTType.png.identifier as CFString,1,nil)!
CGImageDestinationAddImage(dst,bitmap.makeImage()!,nil)
precondition(CGImageDestinationFinalize(dst))
