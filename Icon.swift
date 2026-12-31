import AppKit

// Draw the Icon Composer vectors without the macOS tile for template-image contexts.
let logo = NSBitmapImageRep(
  bitmapDataPlanes: nil, pixelsWide: 400, pixelsHigh: 320, bitsPerSample: 8, samplesPerPixel: 4,
  hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: logo)
for layer in ["Foreleg", "Wing", "Leg", "Head"] {
  guard let image = NSImage(contentsOfFile: "Cricket.icon/Assets/\(layer).svg") else {
    fatalError("Missing Cricket artwork: \(layer)")
  }
  image.draw(in: NSRect(x: -53, y: -92, width: 512, height: 512),
             from: .zero, operation: .sourceOver, fraction: layer == "Wing" ? 0.72 : 1)
}
NSGraphicsContext.current = nil
try logo.representation(using: .png, properties: [:])!.write(
  to: URL(fileURLWithPath: ".build/Mark.png"))
