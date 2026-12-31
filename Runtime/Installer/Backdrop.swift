import AppKit

// Finder draws the app, Applications alias and their localized names.
let bounds = NSRect(x: 0, y: 0, width: 680, height: 420)
func gray(_ white: CGFloat, _ alpha: CGFloat = 1) -> NSColor {
    NSColor(srgbRed: white, green: white, blue: white, alpha: alpha)
}

func label(_ text: String, top: CGFloat, size: CGFloat, weight: NSFont.Weight,
           color: NSColor, spacing: CGFloat) {
    let title = NSAttributedString(string: text, attributes: [
        .font: NSFont.systemFont(ofSize: size, weight: weight),
        .foregroundColor: color, .kern: spacing
    ])
    title.draw(at: NSPoint(x: (680 - title.size().width) / 2, y: top))
}

func draw() {
    NSGradient(colors: [gray(0.135), gray(0.035), gray(0.08)])!.draw(in: bounds, angle: 80)
    let glow = NSGradient(colors: [gray(1, 0.14), gray(1, 0)])!
    glow.draw(fromCenter: NSPoint(x: 340, y: -80), radius: 0,
              toCenter: NSPoint(x: 340, y: -80), radius: 310, options: [])
    label("Cricket", top: 31, size: 44, weight: .semibold, color: gray(0.97), spacing: -1.6)
    label("Drag Cricket into Applications to install.", top: 90, size: 17,
          weight: .regular, color: gray(0.81), spacing: -0.25)

    for x: CGFloat in [162, 518] {
        let plate = NSBezierPath(roundedRect: NSRect(x: x - 89, y: 138, width: 178, height: 178),
                                 xRadius: 40, yRadius: 40)
        NSGradient(colors: [gray(1, 0.14), gray(1, 0.045)])!.draw(in: plate, angle: 90)
        gray(1, 0.17).setStroke()
        plate.lineWidth = 0.8
        plate.stroke()

        // Finder draws black labels on image backgrounds, even in dark mode.
        let caption = NSBezierPath(roundedRect: NSRect(x: x - 67, y: 268, width: 134, height: 27),
                                   xRadius: 13.5, yRadius: 13.5)
        NSGradient(colors: [gray(0.95), gray(0.74)])!.draw(in: caption, angle: 90)
    }

    // The voice meter tapers into the direction of the drag.
    let heights: [CGFloat] = [5, 10, 18, 11, 24, 40, 27, 15, 30, 52, 37, 23, 14, 24, 16, 8]
    for (index, height) in heights.enumerated() {
        gray(1, 0.32 + CGFloat(index) * 0.04).setFill()
        NSBezierPath(roundedRect: NSRect(x: 273 + CGFloat(index) * 6, y: 212 - height/2,
                                         width: 3.5, height: height), xRadius: 2, yRadius: 2).fill()
    }
    let arrow = NSBezierPath()
    arrow.move(to: NSPoint(x: 371, y: 212))
    arrow.line(to: NSPoint(x: 404, y: 212))
    arrow.move(to: NSPoint(x: 393, y: 201))
    arrow.line(to: NSPoint(x: 404, y: 212))
    arrow.line(to: NSPoint(x: 393, y: 223))
    arrow.lineJoinStyle = .round
    arrow.lineCapStyle = .round
    arrow.lineWidth = 3.5
    gray(0.96).setStroke()
    arrow.stroke()

    for i in 0...60 {
        let t = CGFloat(i) / 60
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: -5, y: 320 + 80*t))
        wave.curve(to: NSPoint(x: 690, y: 317 + 95*t),
                   controlPoint1: NSPoint(x: 246, y: 468 - 170*t),
                   controlPoint2: NSPoint(x: 435, y: 254 + 210*t))
        gray(1, 0.04 + 0.46 * sin(.pi * t)).setStroke()
        wave.lineWidth = 0.65
        wave.stroke()
    }
}

for scale in [1, 2] {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 680 * scale,
        pixelsHigh: 420 * scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
        isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = bounds.size
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    NSAffineTransform(transform: AffineTransform(scaleByX: 1, byY: -1)).concat()
    NSAffineTransform(transform: AffineTransform(translationByX: 0, byY: -420)).concat()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: NSGraphicsContext.current!.cgContext, flipped: true)
    draw()
    NSGraphicsContext.restoreGraphicsState()
    let file = scale == 1 ? "background.png" : "background@2x.png"
    try bitmap.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent(file))
}
