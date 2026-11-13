import AppKit
// usage: logo <pages.png> <cover.png> <scale> <out.png>
// 아이콘 레이어 두 장을 아이콘과 같은 색·크기로 합쳐 투명 PNG 한 장을 만든다.
let a = CommandLine.arguments
let scale = CGFloat(Double(a[3])!)
let n = 1024
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
func load(_ p: String) -> CGImage {
    CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(URL(fileURLWithPath: p) as CFURL, nil)!, 0, nil)!
}
let side = CGFloat(n) * scale, o = (CGFloat(n) - side) / 2
let rect = CGRect(x: o, y: o, width: side, height: side)
for (path, hex) in [(a[1], 0x1C4433), (a[2], 0xF4EDDB)] {
    ctx.saveGState()
    ctx.clip(to: rect, mask: load(path))
    ctx.setFillColor(CGColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
                             blue: CGFloat(hex & 255) / 255, alpha: 1))
    ctx.fill(rect)
    ctx.restoreGState()
}
let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: a[4]))
