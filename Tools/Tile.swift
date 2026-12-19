import AppKit

let directory = URL(fileURLWithPath: "Build/Launch.iconset", isDirectory: true)
try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
func tint(_ h: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat(h >> 16) / 255, green: CGFloat((h >> 8) & 255) / 255,
    blue: CGFloat(h & 255) / 255, alpha: 1)
}
for unit in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let size = unit * scale
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    var t = AffineTransform()
    t.scale(CGFloat(size) / 1024)
    (t as NSAffineTransform).concat()
    let base = NSBezierPath(
      roundedRect: NSRect(x: 99, y: 99, width: 826, height: 826), xRadius: 185, yRadius: 185)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(white: 0, alpha: 0.26)
    shadow.shadowBlurRadius = 20
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    NSColor.white.setFill()
    base.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(starting: tint(0xf8fafc), ending: tint(0xa9afb8))!.draw(in: base, angle: -88)
    NSColor.white.withAlphaComponent(0.65).setStroke()
    base.lineWidth = 4
    base.stroke()
    let palettes = [
      (0xff7860, 0xfe3042), (0xffcd4d, 0xfc8320), (0xe6f456, 0x6ecd39),
      (0x42e4f1, 0x09abba), (0x55bdfb, 0x186cf0), (0x8582ff, 0x4641dc),
      (0xff83c6, 0xef3b7e), (0xda8bff, 0x9949df), (0x8599b2, 0x44536e),
    ]
    for (i, p) in palettes.enumerated() {
      let x = 512 + (i % 3 - 1) * 222
      let y = 512 + (1 - i / 3) * 222
      let r = NSRect(x: x - 91, y: y - 91, width: 182, height: 182)
      let path = NSBezierPath(roundedRect: r, xRadius: 47, yRadius: 47)
      NSColor.white.withAlphaComponent(0.6).setStroke()
      path.lineWidth = 4
      path.stroke()
      NSGradient(starting: tint(p.0), ending: tint(p.1))!.draw(in: path, angle: -80)
    }
    NSGraphicsContext.restoreGraphicsState()
    let path = directory.appendingPathComponent(
      "icon_\(unit)x\(unit)" + (scale == 2 ? "@2x" : "") + ".png")
    try rep.representation(using: .png, properties: [:])!.write(to: path)
  }
}
