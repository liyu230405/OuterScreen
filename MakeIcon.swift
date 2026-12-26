import AppKit

// Rebuild the application icon using only macOS frameworks.
private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private func rgb(_ hex: Int, _ a: CGFloat = 1) -> CGColor {
    let values = [16, 8, 0].map { CGFloat((hex >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: values + [a])!
}

private func drawIcon(size: Int) -> CGImage {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: space,
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    let unit = CGFloat(size) / 1024
    ctx.translateBy(x: 0, y: CGFloat(size))
    ctx.scaleBy(x: unit, y: -unit)

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
               cornerWidth: r, cornerHeight: r, transform: nil)
    }
    func fill(_ shape: CGPath, _ color: CGColor) {
        ctx.setFillColor(color)
        ctx.addPath(shape)
        ctx.fillPath()
    }
    func stroke(_ shape: CGPath, _ color: CGColor, _ width: CGFloat) {
        ctx.setLineWidth(width)
        ctx.setStrokeColor(color)
        ctx.addPath(shape)
        ctx.strokePath()
    }
    func shadow(_ shape: CGPath, _ offset: CGFloat, _ blur: CGFloat, _ opacity: CGFloat) {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -offset * unit),
                      blur: blur * unit, color: rgb(0x021339, opacity))
        fill(shape, rgb(0x112544))
        ctx.restoreGState()
    }
    func wash(_ path: CGPath, _ colors: [CGColor], _ start: CGPoint, _ end: CGPoint) {
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        let gradient = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil)!
        ctx.drawLinearGradient(gradient, start: start, end: end,
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }
    func vertical(_ path: CGPath, _ colors: [CGColor]) {
        let rect = path.boundingBoxOfPath
        wash(path, colors, CGPoint(x: 0, y: rect.minY), CGPoint(x: 0, y: rect.maxY))
    }

    // Continuous corners leave the same optical inset as native macOS app tiles.
    let tile = CGMutablePath()
    tile.move(to: CGPoint(x: 385, y: 100))
    for index in 0..<4 {
        let tx = CGAffineTransform(translationX: 512, y: 512)
            .rotated(by: CGFloat(index) * .pi / 2)
            .translatedBy(x: -512, y: -512)
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: x, y: y).applying(tx)
        }
        tile.addLine(to: at(639, 100))
        tile.addCurve(to: at(866, 158), control1: at(777, 100), control2: at(820, 111))
        tile.addCurve(to: at(924, 385), control1: at(913, 204), control2: at(924, 247))
    }
    tile.closeSubpath()
    shadow(tile, 14, 28, 0.25)
    wash(tile, [rgb(0x1ab8cd), rgb(0x1166b4), rgb(0x0c367d), rgb(0x0c194e)],
         CGPoint(x: 210, y: 110), CGPoint(x: 809, y: 932))
    ctx.saveGState()
    ctx.addPath(tile)
    ctx.clip()
    let glow = CGGradient(colorsSpace: space, colors: [rgb(0xb9ffee, 0.55), rgb(0x19bafa, 0)] as CFArray,
                          locations: nil)!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: 165, y: 106), startRadius: 0,
                           endCenter: CGPoint(x: 165, y: 106), endRadius: 675, options: [])
    stroke(tile, rgb(0xd3ffff, 0.42), 8)
    ctx.restoreGState()

    // The external screen floats above a satin-finish pedestal.
    let foot = box(420, 693, 250, 32, 16)
    let neck = box(502, 579, 86, 129, 11)
    shadow(foot, 11, 18, 0.52)
    shadow(neck, 11, 18, 0.30)
    vertical(neck, [rgb(0x4f7ca2), rgb(0xa7cbe1), rgb(0xf1fbff)])
    vertical(foot, [rgb(0xffffff), rgb(0xe6f6ff), rgb(0x89b7d9)])
    let rim = box(234, 242, 622, 370, 43)
    shadow(rim, 25, 36, 0.53)
    vertical(rim, [rgb(0xdaf2ff), rgb(0x77a3cc)])
    let face = box(234, 237, 622, 367, 43)
    wash(face, [rgb(0xffffff), rgb(0xf0fcff), rgb(0xc0dfef)],
         CGPoint(x: 455, y: 251), CGPoint(x: 606, y: 611))
    stroke(face, rgb(0xffffff, 0.66), 3)

    let inset: CGFloat = size <= 32 ? 35 : 25
    let glass = box(234 + inset, 237 + inset, 622 - 2 * inset, 367 - 2 * inset, 20)
    wash(glass, [rgb(0xeaffff), rgb(0x77edf8), rgb(0x0cade6)],
         CGPoint(x: 714, y: 240), CGPoint(x: 528, y: 570))
    ctx.saveGState()
    ctx.addPath(glass)
    ctx.clip()
    func wave(_ left: CGFloat, _ right: CGFloat, _ control1: CGPoint, _ control2: CGPoint) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 240, y: left))
        path.addCurve(to: CGPoint(x: 845, y: right), control1: control1, control2: control2)
        path.addLine(to: CGPoint(x: 845, y: 615))
        path.addLine(to: CGPoint(x: 240, y: 615))
        path.closeSubpath()
        return path
    }
    let crest = wave(489, 290, CGPoint(x: 565, y: 548), CGPoint(x: 600, y: 267))
    wash(crest, [rgb(0x1661db), rgb(0x1dbcfa), rgb(0x9affff)],
         CGPoint(x: 478, y: 595), CGPoint(x: 626, y: 308))
    let swell = wave(556, 367, CGPoint(x: 549, y: 618), CGPoint(x: 621, y: 393))
    wash(swell, [rgb(0x0b348f), rgb(0x176ee8), rgb(0x2acbff)],
         CGPoint(x: 639, y: 623), CGPoint(x: 807, y: 382))
    ctx.restoreGState()
    stroke(glass, rgb(0x153a8d, 0.25), 3)

    // The laptop is deliberately unlit, with a subdued reflection in the glass.
    let laptop = box(203, 543, 269, 196, 23)
    shadow(laptop, 15, 23, 0.52)
    vertical(laptop, [rgb(0xf1fcff), rgb(0xacd4ea)])
    let edge: CGFloat = size <= 32 ? 22 : 13
    let black = box(203 + edge, 543 + edge, 269 - edge * 2, 196 - edge, 12)
    wash(black, [rgb(0x344769), rgb(0x0b1b35), rgb(0x060e22)],
         CGPoint(x: 237, y: 546), CGPoint(x: 377, y: 747))
    let base = CGMutablePath()
    base.move(to: CGPoint(x: 178, y: 725))
    base.addLine(to: CGPoint(x: 497, y: 725))
    base.addQuadCurve(to: CGPoint(x: 502, y: 732), control: CGPoint(x: 504, y: 725))
    base.addQuadCurve(to: CGPoint(x: 459, y: 759), control: CGPoint(x: 497, y: 759))
    base.addLine(to: CGPoint(x: 216, y: 759))
    base.addQuadCurve(to: CGPoint(x: 173, y: 732), control: CGPoint(x: 178, y: 759))
    base.addQuadCurve(to: CGPoint(x: 178, y: 725), control: CGPoint(x: 171, y: 725))
    base.closeSubpath()
    shadow(base, 9, 14, 0.35)
    vertical(base, [rgb(0xffffff), rgb(0xd2eaf6), rgb(0x84a6c7)])
    if size >= 64 {
        fill(box(306, 725, 63, 9, 4), rgb(0x84a5c4))
    }
    return ctx.makeImage()!
}

guard CommandLine.arguments.count == 2 else {
    FileHandle.standardError.write(Data("Usage: MakeIcon AppIcon.iconset\n".utf8))
    exit(2)
}
let target = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
for points in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let bitmap = NSBitmapImageRep(cgImage: drawIcon(size: points * scale))
        bitmap.size = NSSize(width: points, height: points)
        let suffix = scale == 2 ? "@2x" : ""
        let name = "icon_\(points)x\(points)\(suffix).png"
        try bitmap.representation(using: .png, properties: [:])!
            .write(to: target.appendingPathComponent(name), options: .atomic)
    }
}
