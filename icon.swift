// Draws the app icon. Usage: icon <output.iconset>
import AppKit

func color(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    CGColor(srgbRed: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255, blue: CGFloat(hex & 255) / 255, alpha: a)
}
func gradient(_ c: CGContext, _ r: CGRect, _ top: CGColor, _ bottom: CGColor) {
    let g = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: [top, bottom] as CFArray, locations: [0, 1])!
    c.drawLinearGradient(g, start: CGPoint(x: r.minX, y: r.maxY), end: CGPoint(x: r.maxX, y: r.minY), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func draw(_ c: CGContext) {   // 1024 x 1024, origin bottom left
    let body = CGRect(x: 100, y: 100, width: 824, height: 824)
    let shape = CGPath(roundedRect: body, cornerWidth: 186, cornerHeight: 186, transform: nil)
    c.saveGState()
    c.setShadow(offset: CGSize(width: 0, height: -12), blur: 28, color: color(0x000000, 0.35))
    c.addPath(shape); c.setFillColor(color(0x0B1026)); c.fillPath()
    c.restoreGState()
    c.saveGState()
    c.addPath(shape); c.clip()
    gradient(c, body, color(0x26305E), color(0x070A1A))
    let tiles: [(CGRect, Int, Int)] = [
        (CGRect(x: 212, y: 232, width: 340, height: 560), 0xFFC247, 0xFF4D6D),
        (CGRect(x: 584, y: 528, width: 228, height: 264), 0x5CF2E3, 0x1C8DFF),
        (CGRect(x: 584, y: 232, width: 228, height: 264), 0xC77DFF, 0x6A35FF),
    ]
    for (r, a, b) in tiles {
        let p = CGPath(roundedRect: r, cornerWidth: 48, cornerHeight: 48, transform: nil)
        c.saveGState()
        c.setShadow(offset: .zero, blur: 70, color: color(b, 0.75))
        c.addPath(p); c.setFillColor(color(b)); c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(p); c.clip()
        gradient(c, r, color(a), color(b))
        c.setFillColor(color(0xFFFFFF, 0.22))
        c.fill(CGRect(x: r.minX, y: r.maxY - 74, width: r.width, height: 74))
        c.restoreGState()
        c.addPath(CGPath(roundedRect: r.insetBy(dx: 3, dy: 3), cornerWidth: 45, cornerHeight: 45, transform: nil))
        c.setStrokeColor(color(0xFFFFFF, 0.35)); c.setLineWidth(6); c.strokePath()
        c.setFillColor(color(0xFFFFFF, 0.95))
        for i in 0..<3 { c.fillEllipse(in: CGRect(x: r.minX + 34 + CGFloat(i) * 38, y: r.maxY - 49, width: 24, height: 24)) }
    }
    c.restoreGState()
    c.addPath(CGPath(roundedRect: body.insetBy(dx: 3, dy: 3), cornerWidth: 183, cornerHeight: 183, transform: nil))
    c.setStrokeColor(color(0xFFFFFF, 0.14)); c.setLineWidth(6); c.strokePath()
}
let out = CommandLine.arguments[1]
try! FileManager.default.createDirectory(atPath: out, withIntermediateDirectories: true)
for pt in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let px = pt * scale
        let c = CGContext(data: nil, width: px, height: px, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        c.interpolationQuality = .high
        c.scaleBy(x: CGFloat(px) / 1024, y: CGFloat(px) / 1024)
        draw(c)
        let png = NSBitmapImageRep(cgImage: c.makeImage()!).representation(using: .png, properties: [:])!
        try! png.write(to: URL(fileURLWithPath: "\(out)/icon_\(pt)x\(pt)\(scale == 2 ? "@2x" : "").png"))
    }
}
