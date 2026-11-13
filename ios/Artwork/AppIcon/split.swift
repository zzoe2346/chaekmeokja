import AppKit

// usage: split <book.png> <outdir>
// 크림 배경이 박힌 book.png를 세 장의 투명 레이어로 나눈다.
// pages: 책 실루엣 전체(크림), cover: 초록 표지, shade: 표지보다 어두운 선(검정 알파).
let args = CommandLine.arguments
let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil)!
let cg = CGImageSourceCreateImageAtIndex(source, 0, nil)!
print("size", cg.width, cg.height, cg.alphaInfo.rawValue)
let w = cg.width, h = cg.height
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
let px = Array(UnsafeBufferPointer(start: ctx.data!.assumingMemoryBound(to: UInt8.self), count: w * h * 4))

func color(_ x: Int, _ y: Int) -> (Double, Double, Double) {
    let i = (y * w + x) * 4
    let a = max(Double(px[i + 3]) / 255, 0.001)
    return (Double(px[i]) / a, Double(px[i + 1]) / a, Double(px[i + 2]) / a)
}
func alpha(_ x: Int, _ y: Int) -> Double { Double(px[(y * w + x) * 4 + 3]) / 255 }
// 기준 색: 바깥 크림, 표지 초록.
let C = color(600, 300)
let G = color(520, 560)
print("cream", C, "green", G)
let d = (C.0 - G.0, C.1 - G.1, C.2 - G.2)
let dd = d.0 * d.0 + d.1 * d.1 + d.2 * d.2
func t(_ x: Int, _ y: Int) -> Double {
    let p = color(x, y)
    let v = ((p.0 - G.0) * d.0 + (p.1 - G.1) * d.1 + (p.2 - G.2) * d.2) / dd
    return v
}
func save(_ name: String, _ fill: (Int, Int) -> (UInt8, UInt8, UInt8, Double)) {
    var out = [UInt8](repeating: 0, count: w * h * 4)
    for y in 0..<h {
        for x in 0..<w {
            let (r, g, b, a) = fill(x, y)
            let i = (y * w + x) * 4
            let al = max(0, min(1, a))
            out[i] = UInt8(Double(r) * al); out[i + 1] = UInt8(Double(g) * al)
            out[i + 2] = UInt8(Double(b) * al); out[i + 3] = UInt8(al * 255)
        }
    }
    let octx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: cs,
                         bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    octx.data!.copyMemory(from: out, byteCount: out.count)
    let rep = NSBitmapImageRep(cgImage: octx.makeImage()!)
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: args[2] + "/" + name))
}
// 실루엣 알파: 안쪽 1, 경계 띠는 초록 정도, 바깥 0.
func silhouette(_ x: Int, _ y: Int) -> Double { alpha(x, y) }
let cream = (UInt8(C.0), UInt8(C.1), UInt8(C.2))
let green = (UInt8(G.0), UInt8(G.1), UInt8(G.2))
save("pages.png") { x, y in (cream.0, cream.1, cream.2, silhouette(x, y)) }
save("cover.png") { x, y in
    let i = y * w + x
    _ = i
    let a = max(0, min(1, 1 - t(x, y))) * silhouette(x, y)
    return (green.0, green.1, green.2, a)
}
save("shade.png") { x, y in
    let i = y * w + x
    _ = i
    // 표지 초록보다 어두운 만큼 검정을 얹는다.
    let v = -t(x, y)
    return (0, 0, 0, min(1, max(0, v)) * 1.6 * silhouette(x, y))
}
print("done")
