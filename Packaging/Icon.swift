import AppKit

func drawArrow(_ color: NSColor) {
    let path = NSBezierPath()
    path.move(to: CGPoint(x: 270, y: 582))
    path.curve(to: CGPoint(x: 424, y: 664), controlPoint1: CGPoint(x: 308, y: 640), controlPoint2: CGPoint(x: 351, y: 664))
    path.line(to: CGPoint(x: 744, y: 664))
    path.move(to: CGPoint(x: 644, y: 765))
    path.line(to: CGPoint(x: 745, y: 664))
    path.line(to: CGPoint(x: 644, y: 563))
    path.lineWidth = 82
    path.lineCapStyle = .round
    path.lineJoinStyle = .round
    color.setStroke()
    path.stroke()
}

func render(_ pixels: Int) throws -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                  bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.current = context
    context.cgContext.scaleBy(x: CGFloat(pixels) / 1024, y: CGFloat(pixels) / 1024)
    let shape = NSBezierPath(roundedRect: NSRect(x: 96, y: 96, width: 832, height: 832), xRadius: 187, yRadius: 187)
    NSGradient(starting: NSColor(srgbRed: 0.02, green: 0.23, blue: 0.28, alpha: 1),
               ending: NSColor(srgbRed: 0.04, green: 0.58, blue: 0.52, alpha: 1))!.draw(in: shape, angle: 65)
    drawArrow(.white)
    context.cgContext.translateBy(x: 1024, y: 1024)
    context.cgContext.rotate(by: .pi)
    drawArrow(NSColor(srgbRed: 0.64, green: 1, blue: 0.76, alpha: 1))
    context.flushGraphics()
    return bitmap.representation(using: .png, properties: [:])!
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
for size in [16, 32, 128, 256, 512] {
    for scale in [1, 2] {
        let filename = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
        try render(size * scale).write(to: directory.appendingPathComponent(filename))
    }
}