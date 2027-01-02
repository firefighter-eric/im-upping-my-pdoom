import Foundation
import AppKit

struct Panel: Decodable {
    var plane: String
    var part: String
    var before: String
    var after: String
}
let json = try Data(contentsOf: URL(fileURLWithPath: "data/compare.json"))
let panels = try JSONDecoder().decode([Panel].self, from: json)
let target = URL(fileURLWithPath: CommandLine.arguments[1])
func ink(_ rgb: Int) -> NSColor {
    NSColor(srgbRed: CGFloat(rgb >> 16) / 255, green: CGFloat(rgb >> 8 & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}
let paper = ink(0x0c1929)
let white = ink(0xf6f9fe)
let dim = ink(0xacbbcc)
let rule = ink(0x415167)
let accent = ink(0xff4551)
func bar(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ c: NSColor) {
    c.setFill()
    NSBezierPath(rect: NSRect(x:x, y:720-y-h, width:w, height:h)).fill()
}
@discardableResult
func text(_ s: String, _ x: CGFloat, _ y: CGFloat, _ size: CGFloat, _ color: NSColor, _ strong: Bool = false, _ latin: Bool = false) -> CGFloat {
    let font = latin ? NSFont.systemFont(ofSize: size, weight: strong ? .bold : .medium)
                     : NSFont(name: strong ? "PingFangSC-Semibold" : "PingFangSC-Medium", size: size)!
    let att: [NSAttributedString.Key: Any] = [.font:font,.foregroundColor:color]
    let value = s as NSString
    let ext = value.size(withAttributes:att)
    value.draw(at:NSPoint(x:x,y:round(720-y-ext.height/2)),withAttributes:att)
    return x + ext.width
}
for (index, panel) in panels.enumerated() {
    let img = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide:1280, pixelsHigh:720, bitsPerSample:8,
        samplesPerPixel:4, hasAlpha:true, isPlanar:false, colorSpaceName:.deviceRGB, bytesPerRow:0, bitsPerPixel:0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep:img)!
    NSGraphicsContext.current!.cgContext.clear(CGRect(x:0,y:0,width:1280,height:720))
    bar(0,0,1280,84,paper)
    bar(0,636,1280,84,paper)
    bar(639,84,2,552,paper)
    bar(35,26,5,32,accent)
    let right = text(panel.plane,56,42,34,white,true,true)
    bar(right+24,29,1,26,rule)
    text(panel.part,right+47,42,30,white,true)
    text("材质对比",907,42,21,dim)
    for n in 0..<6 { bar(1012+CGFloat(n)*23,40,17,4,n == index ? accent : rule) }
    text(String(format:"%02d",index+1),1171,42,22,white,true,true)
    text("/ 06",1206,42,21,dim,false,true)
    for i in [0,1] {
        let offset=CGFloat(i*640)
        bar(offset+35,666,4,24,i == 1 ? accent : dim)
        text(i == 1 ? "升级后" : "升级前",offset+53,678,26,white,true)
        bar(offset+153,667,1,22,rule)
        let w=text(i == 1 ? panel.after : panel.before,offset+178,678,24,i == 1 ? white : dim)
        precondition(w < offset+618)
    }
    NSGraphicsContext.restoreGraphicsState()
    let png=img.representation(using:.png, properties:[:])!
    try png.write(to:target.appendingPathComponent("title-\(index).png"))
}
