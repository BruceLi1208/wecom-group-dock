import AppKit

let folder = URL(fileURLWithPath: CommandLine.arguments[1])

func drawIcon(_ pixels: Int) throws -> Data {
    guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: rep) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels)/1024, y: CGFloat(pixels)/1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 100, y: 100, width: 824, height: 824), xRadius: 183, yRadius: 183)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowOffset = NSSize(width: 0, height: -13)
    shadow.shadowBlurRadius = 29
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.28)
    shadow.set()
    NSColor.white.setFill()
    tile.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: NSColor(srgbRed: 0.14, green: 0.78, blue: 0.80, alpha: 1),
               ending: NSColor(srgbRed: 0.04, green: 0.30, blue: 0.79, alpha: 1))?.draw(in: tile, angle: -78)
    func line(_ points: [CGPoint], _ width: CGFloat) {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.move(to: points[0])
        for point in points.dropFirst() { path.line(to: point) }
        NSColor.white.setStroke()
        path.stroke()
    }
    line([CGPoint(x: 273,y: 447), CGPoint(x: 273,y: 301), CGPoint(x: 751,y: 301), CGPoint(x: 751,y: 447)], 71)
    line([CGPoint(x: 512,y: 757), CGPoint(x: 512,y: 473)], 79)
    line([CGPoint(x: 381,y: 587), CGPoint(x: 512,y: 456), CGPoint(x: 643,y: 587)], 79)
    context.flushGraphics()
    guard let png = rep.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    return png
}

for size in [16,32,128,256,512] {
    for scale in 1...2 {
        let filename = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
        try drawIcon(size * scale).write(to: folder.appendingPathComponent(filename))
    }
}
