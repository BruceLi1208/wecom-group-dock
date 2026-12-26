import CoreGraphics
import CoreImage
import Foundation
import ImageIO
import UniformTypeIdentifiers

// 琉璃聚群匣 · Crystalline Group Dock. All artwork uses a bottom-up 1024 pt canvas.
let p3 = CGColorSpace(name: CGColorSpace.displayP3)!
let white = 0xFFFFFF

func color(_ rgb: Int, _ alpha: CGFloat = 1) -> CGColor {
    let channels = [16, 8, 0].map { CGFloat((rgb >> $0) & 255) / 255 }
    return CGColor(colorSpace: p3, components: channels + [alpha])!
}

func bitmap(_ width: Int, _ height: Int) throws -> CGContext {
    guard let ctx = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
                              space: p3, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { throw CocoaError(.fileWriteUnknown) }
    ctx.interpolationQuality = .high
    return ctx
}

func png(_ image: CGImage, at url: URL) throws {
    guard let output = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    CGImageDestinationAddImage(output, image, nil)
    guard CGImageDestinationFinalize(output) else { throw CocoaError(.fileWriteUnknown) }
}

func squircle(_ rect: CGRect, exponent n: CGFloat = 4.8) -> CGPath {
    // Polar sampling keeps the axis crossings smooth, including near the flat edges.
    let path = CGMutablePath()
    for i in 0..<1024 {
        let angle = CGFloat(i) * .pi / 512
        let x = cos(angle), y = sin(angle)
        let r = rect.width / 2 * pow(pow(abs(x), n) + pow(abs(y), n), -1 / n)
        let p = CGPoint(x: rect.midX + r * x, y: rect.midY + r * y)
        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
    }
    path.closeSubpath()
    return path
}

extension CGContext {
    func clipped(_ shape: CGPath, _ draw: () -> Void) {
        saveGState()
        addPath(shape)
        clip()
        draw()
        restoreGState()
    }

    func ramp(_ colors: [CGColor], _ start: CGPoint, _ end: CGPoint, stops: [CGFloat]? = nil) {
        let gradient = CGGradient(colorsSpace: p3, colors: colors as CFArray, locations: stops)!
        drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    func mist(_ rgb: Int, _ alpha: CGFloat, _ center: CGPoint, _ rx: CGFloat, _ ry: CGFloat) {
        saveGState()
        translateBy(x: center.x, y: center.y)
        scaleBy(x: rx, y: ry)
        let colors = [color(rgb, alpha), color(rgb, alpha * 0.54), color(rgb, 0)]
        let gradient = CGGradient(colorsSpace: p3, colors: colors as CFArray, locations: [0, 0.46, 1])!
        drawRadialGradient(gradient, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        restoreGState()
    }

    func bevel(_ shape: CGPath, _ width: CGFloat, _ start: CGFloat, _ end: CGFloat) {
        let r = shape.boundingBoxOfPath
        let edge = shape.copy(strokingWithWidth: width * 2, lineCap: .round, lineJoin: .round, miterLimit: 2)
        clipped(shape) {
            clipped(edge) {
                ramp([color(white, start), color(white, end)], CGPoint(x: r.minX, y: r.maxY),
                     CGPoint(x: r.maxX, y: r.minY))
            }
        }
    }

    func shadowOutside(_ shape: CGPath, _ offset: CGFloat, _ blur: CGFloat, _ shade: CGColor) {
        // Exclude the silhouette so the shadow cannot darken the transparent glass.
        saveGState()
        addRect(CGRect(x: 0, y: 0, width: 1024, height: 1024))
        addPath(shape)
        clip(using: .evenOdd)
        let scale = abs(ctm.a)
        setShadow(offset: CGSize(width: 0, height: offset * scale), blur: blur * scale, color: shade)
        setFillColor(color(0))
        addPath(shape)
        fillPath()
        restoreGState()
    }
}

func cradle() -> CGPath {
    let p = CGMutablePath()
    p.move(to: CGPoint(x: 224, y: 398))
    p.addCurve(to: CGPoint(x: 304, y: 478), control1: CGPoint(x: 224, y: 458), control2: CGPoint(x: 244, y: 478))
    p.addLine(to: CGPoint(x: 402, y: 478))
    p.addCurve(to: CGPoint(x: 512, y: 442), control1: CGPoint(x: 454, y: 478), control2: CGPoint(x: 452, y: 442))
    p.addCurve(to: CGPoint(x: 622, y: 478), control1: CGPoint(x: 572, y: 442), control2: CGPoint(x: 570, y: 478))
    p.addLine(to: CGPoint(x: 720, y: 478))
    p.addCurve(to: CGPoint(x: 800, y: 398), control1: CGPoint(x: 780, y: 478), control2: CGPoint(x: 800, y: 458))
    p.addLine(to: CGPoint(x: 800, y: 300))
    p.addCurve(to: CGPoint(x: 704, y: 204), control1: CGPoint(x: 800, y: 229), control2: CGPoint(x: 775, y: 204))
    p.addLine(to: CGPoint(x: 320, y: 204))
    p.addCurve(to: CGPoint(x: 224, y: 300), control1: CGPoint(x: 249, y: 204), control2: CGPoint(x: 224, y: 229))
    p.closeSubpath()
    return p
}

func artwork() throws -> CGImage {
    let c = try bitmap(2048, 2048)
    c.scaleBy(x: 2, y: 2)
    let tile = squircle(CGRect(x: 100, y: 100, width: 824, height: 824))
    c.shadowOutside(tile, -14, 30, color(0, 0.28))
    c.clipped(tile) {
        c.ramp([color(0x2C9BFF), color(0x115CE8), color(0x091E52)],
               CGPoint(x: 170, y: 854), CGPoint(x: 854, y: 170), stops: [0, 0.47, 1])
        c.mist(0x72E0FF, 0.38, CGPoint(x: 232, y: 861), 580, 472)
        c.mist(0x100F53, 0.48, CGPoint(x: 832, y: 164), 462, 445)
        c.mist(0x1FBCFF, 0.26, CGPoint(x: 112, y: 264), 361, 310)
        c.mist(white, 0.15, CGPoint(x: 390, y: 933), 416, 80)
    }
    c.bevel(tile, 3.5, 0.58, 0.10)

    for index in 0..<4 {
        let mint = index == 3
        let x = CGFloat(350 + (index % 2) * 176 + (mint ? 10 : 0))
        let y = CGFloat(611 - (index / 2) * 176 - (mint ? 14 : 0))
        let shape = squircle(CGRect(x: x, y: y, width: 148, height: 148), exponent: 4.3)
        if mint { c.mist(0x2EE6A6, 0.30, CGPoint(x: x + 74, y: y + 24), 165, 144) }
        c.shadowOutside(shape, -10, 18, color(0x021345, 0.32))
        c.clipped(shape) {
            let shades = mint ? [color(0x5EF2BA), color(0x14B881)] : [color(white, 0.94), color(0xDCEEFF, 0.76)]
            c.ramp(shades, CGPoint(x: x + 35, y: y + 148), CGPoint(x: x + 104, y: y))
            c.mist(white, mint ? 0.37 : 0.50, CGPoint(x: x + 36, y: y + 145), 110, 50)
            c.mist(mint ? 0x99FFE2 : 0xF0FDFF, 0.43, CGPoint(x: x + 105, y: y + 1), 91, 22)
        }
        c.bevel(shape, 2.5, 0.94, 0.26)
    }

    // Refract the actual lower crystals through a slightly magnified frosted layer.
    let pocket = cradle()
    let source = CIImage(cgImage: c.makeImage()!)
    let blur = source.applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 32])
    let renderer = CIContext(options: [.workingColorSpace: p3, .outputColorSpace: p3, .useSoftwareRenderer: true])
    guard let refracted = renderer.createCGImage(blur, from: source.extent) else { throw CocoaError(.fileWriteUnknown) }
    c.shadowOutside(pocket, -14, 24, color(0, 0.24))
    c.clipped(pocket) {
        c.draw(refracted, in: CGRect(x: -24, y: -46, width: 1072, height: 1090))
        c.ramp([color(white, 0.42), color(white, 0.18)], CGPoint(x: 512, y: 478), CGPoint(x: 512, y: 204))
        c.mist(0x2EE6A6, 0.30, CGPoint(x: 616, y: 463), 127, 95)
        c.mist(0x7CE8FF, 0.22, CGPoint(x: 514, y: 198), 357, 85)
        c.mist(white, 0.22, CGPoint(x: 230, y: 464), 148, 210)
        c.mist(0x87F7FF, 0.29, CGPoint(x: 798, y: 284), 40, 115)
        let lip = pocket.copy(strokingWithWidth: 8, lineCap: .round, lineJoin: .round, miterLimit: 2)
        c.clipped(lip) {
            c.ramp([color(white, 0.92), color(white, 0.90), color(white, 0.08), color(0x96EBFF, 0.5)],
                   CGPoint(x: 512, y: 478), CGPoint(x: 512, y: 204), stops: [0, 0.14, 0.5, 1])
        }
        let edge = pocket.copy(strokingWithWidth: 24, lineCap: .round, lineJoin: .round, miterLimit: 2)
        c.clipped(edge) {
            c.mist(white, 0.36, CGPoint(x: 306, y: 214), 148, 44)
            c.mist(white, 0.31, CGPoint(x: 739, y: 467), 86, 69)
        }
    }
    c.bevel(pocket, 1.8, 0.7, 0.28)
    return c.makeImage()!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let master = try artwork()
for size in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let pixels = size * scale
        let canvas = try bitmap(pixels, pixels)
        canvas.draw(master, in: CGRect(x: 0, y: 0, width: pixels, height: pixels))
        let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try png(canvas.makeImage()!, at: folder.appendingPathComponent(name))
    }
}


// Read back the actual exported PNGs at 1:1, including the 32 pt @2x rendition.
func preview(_ destination: URL) throws {
    let c = try bitmap(960, 1060)
    for dark in [true, false] {
        let y: CGFloat = dark ? 0 : 530
        c.clipped(CGPath(rect: CGRect(x: 0, y: y, width: 960, height: 530), transform: nil)) {
            let top = CGPoint(x: 75, y: y + 530)
            let bottom = CGPoint(x: 875, y: y)
            c.ramp(dark ? [color(0x26376A), color(0x141B39), color(0x081228)]
                        : [color(0xDEEFFF), color(0xB0D4F6), color(0xFADEC8)], top, bottom)
            c.mist(dark ? 0x105D97 : 0x86CEFC, 0.70, CGPoint(x: 710, y: y + 520), 620, 360)
            c.mist(dark ? 0x533E89 : 0xFEFCFF, 0.65, CGPoint(x: 465, y: y), 440, 280)
            let dock = CGPath(roundedRect: CGRect(x: 30, y: y + 172, width: 900, height: 186),
                              cornerWidth: 52, cornerHeight: 52, transform: nil)
            c.clipped(dock) {
                c.ramp([color(white, dark ? 0.15 : 0.56), color(white, dark ? 0.07 : 0.32)],
                       CGPoint(x: 480, y: y + 358), CGPoint(x: 480, y: y + 172))
            }
            c.bevel(dock, 1.5, dark ? 0.28 : 0.86, dark ? 0.05 : 0.30)
        }
        for (size, x) in [(512, 10), (128, 538), (64, 722), (32, 850)] {
            let file = size == 64 ? "icon_32x32@2x.png" : "icon_\(size)x\(size).png"
            guard let source = CGImageSourceCreateWithURL(folder.appendingPathComponent(file) as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil), image.width == size, image.height == size
            else { throw CocoaError(.fileReadCorruptFile) }
            c.draw(image, in: CGRect(x: CGFloat(x), y: y + CGFloat(530 - size) / 2, width: CGFloat(size), height: CGFloat(size)))
        }
    }
    try png(c.makeImage()!, at: destination)
}

if CommandLine.arguments.count == 3 {
    try preview(URL(fileURLWithPath: CommandLine.arguments[2]))
}
