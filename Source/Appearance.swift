import AppKit
import Accelerate
import ImageIO

struct Metrics {
  static let fieldRadius: CGFloat = 6
  let size: CGSize
  var w: CGFloat { size.width }
  var h: CGFloat { size.height }
  var scale: CGFloat { min(w / 1280, h / 800) }
  var top: CGFloat { max(14, min(48, h * 0.034)) }
  var stepX: CGFloat { min(w / 7.6, h * 0.213) }
  // Resist progressively, keeping the outside column inside the folder.
  func edgeOffset(_ travel: CGFloat) -> CGFloat {
    let limit = min(50, stepX * 0.23, stepX * 0.53 - dim * 0.5)
    guard limit > 0 else { return 0 }
    return limit * travel / (abs(travel) + 2.2 * limit)
  }
  var stepY: CGFloat { min((h - top - 52) / 5.65, w * 0.129) }
  var dim: CGFloat { min(stepX * 0.77, stepY * 0.76, 140) }
  var label: CGFloat { max(10, min(14, stepY * 0.11)) }
  var first: CGFloat { max(top + 38 + dim / 2, h * 0.155) }
  var last: CGFloat { first + 4 * stepY }
  var dotY: CGFloat { min(h - 25, last + dim * 0.5 + label + max(21, stepY * 0.24)) }
  var search: NSRect { NSRect(x: (w - 216) / 2, y: top, width: 216, height: 24).integral }
  func point(_ index: Int, folderRows: Int = 0) -> CGPoint {
    let row = CGFloat(index / 7)
    let cy =
      folderRows > 0
      ? (first + last) / 2 - CGFloat(folderRows - 1) * stepY / 2 + stepY * 0.10 : first
    return CGPoint(x: w / 2 + CGFloat(index % 7 - 3) * stepX, y: cy + row * stepY)
  }
  func panel(_ rows: Int) -> NSRect {
    let p = point(0, folderRows: rows)
    return NSRect(
      x: w / 2 - stepX * 3.55, y: p.y - stepY * 0.56, width: stepX * 7.1,
      height: CGFloat(rows) * stepY + stepY * 0.28)
  }
}

// Drawing and hit testing share the same rounded outline, including the corners.
struct FolderTitle {
  static let font = NSFont.systemFont(ofSize: 23)
  let name: String
  let editing: Bool
  let outline: NSBezierPath
  let textFrame: NSRect

  init(_ name: String, above panel: NSRect, editing: Bool = false) {
    self.name = name
    self.editing = editing
    let size = (name as NSString).size(withAttributes: [.font: Self.font])
    let width = min(panel.width * 0.8, max(editing ? 132 : 42, ceil(size.width) + 20))
    let rect = NSRect(x: panel.midX - width / 2, y: panel.minY - 42,
                      width: width, height: 33)
    outline = NSBezierPath(roundedRect: rect, xRadius: Metrics.fieldRadius, yRadius: Metrics.fieldRadius)
    let height = ceil(Self.font.ascender - Self.font.descender + Self.font.leading)
    textFrame = rect.insetBy(dx: 7, dy: (rect.height - height) / 2)
  }

  func draw() {
    NSColor.bright(editing ? 0.09 : 0.022).setFill()
    outline.fill()
    NSColor.bright(editing ? 0.42 : 0.19).setStroke()
    outline.lineWidth = 0.8
    outline.stroke()
    if !editing { caption(name, in: textFrame, font: Self.font, color: .bright(0.82), shadowAlpha: 0.38) }
  }
}

enum Background {
  static func prepare(_ source: URL?, size: NSSize) -> NSImage? {
    guard let source, source.isFileURL,
      let src = CGImageSourceCreateWithURL(source as CFURL, nil),
      let cg = CGImageSourceCreateThumbnailAtIndex(
        src, 0,
        [
          kCGImageSourceCreateThumbnailFromImageAlways: true,
          kCGImageSourceThumbnailMaxPixelSize: 640,
          kCGImageSourceCreateThumbnailWithTransform: true,
        ] as CFDictionary)
    else { return nil }
    // The result is heavily defocused. Three small separable box blurs on a thumbnail
    // avoid GPU context creation and complete before the first visible frame.
    let w = 480, h = max(1, min(1440, Int((480 * size.height / max(1, size.width)).rounded())))
    let color = CGColorSpaceCreateDeviceRGB()
    func bitmap() -> CGContext? {
      CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
        space: color, bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue)
    }
    guard let a = bitmap(), let b = bitmap(), let srcData = a.data, let dstData = b.data else { return nil }
    let ratio = max(CGFloat(w) / CGFloat(cg.width), CGFloat(h) / CGFloat(cg.height))
    let width = CGFloat(cg.width) * ratio, height = CGFloat(cg.height) * ratio
    a.interpolationQuality = .high
    a.draw(cg, in: CGRect(x: (CGFloat(w) - width)/2, y: (CGFloat(h) - height)/2,
                            width: width, height: height))
    var srcBuffer = vImage_Buffer(data: srcData, height: UInt(h), width: UInt(w), rowBytes: a.bytesPerRow)
    var dstBuffer = vImage_Buffer(data: dstData, height: UInt(h), width: UInt(w), rowBytes: b.bytesPerRow)
    defer { withExtendedLifetime((a,b)) {} }
    for _ in 0..<3 {
      guard vImageBoxConvolve_ARGB8888(&srcBuffer, &dstBuffer, nil, 0, 0, 33, 33, nil,
                                        vImage_Flags(kvImageEdgeExtend)) == kvImageNoError else { return nil }
      swap(&srcBuffer, &dstBuffer)
    }
    guard let filtered = b.makeImage() else { return nil }
    return NSImage(cgImage: filtered, size: size)
  }
}

final class IconImages {
  private var cache = [String: NSImage]()
  private let textures = NSCache<NSString, CGImage>()
  var unavailable = Set<String>()

  init() { textures.totalCostLimit = 40 * 1024 * 1024 }

  // Keep a fixed-resolution representation through a zoom. Asking NSImage for
  // a different icon representation at each fractional size can stall the UI.
  @discardableResult func texture(_ app: Icon) -> CGImage? {
    let key = app.id as NSString
    var texture = textures.object(forKey: key)
    if texture == nil {
      // NSWorkspace may return a 1024 px master even for a small proposed rect.
      // Bake a bounded representation, so a grid fits in the cache at once.
      if let cg = rasterize(image(app)) {
        textures.setObject(cg, forKey: key, cost: cg.bytesPerRow * cg.height)
        texture = cg
      }
    }
    return texture
  }

  // Decode in short batches while idle, never synchronously load a whole folder at launch.
  private var warmTimer: Timer?
  func cancelWarmup() {
    warmTimer?.invalidate()
    warmTimer = nil
  }
  func warm(_ icons: [Icon]) {
    cancelWarmup()
    var pending = icons.filter { textures.object(forKey: $0.id as NSString) == nil }[...]
    guard !pending.isEmpty else { return }
    warmTimer = Timer.scheduledTimer(withTimeInterval: 0.012, repeats: true) { [weak self] tick in
      guard let self else { tick.invalidate(); return }
      let deadline = CACurrentMediaTime() + 0.003
      while let app = pending.popFirst() {
        self.texture(app)
        if CACurrentMediaTime() >= deadline { break }
      }
      if pending.isEmpty { self.cancelWarmup() }
    }
  }

  func paint(_ app: Icon, in rect: CGRect, alpha: CGFloat = 1) {
    let texture = texture(app)
    let opacity = alpha * (unavailable.contains(app.id) ? 0.35 : 1)
    if let texture { paintTexture(texture, in: rect, alpha: opacity) }
    else { picture(image(app), in: rect, opacity: opacity) }
  }
  private func rasterize(_ icon: NSImage) -> CGImage? {
    let side = 128
    guard let bitmap = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8,
                                bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: false)
    icon.draw(in: CGRect(x: 0, y: 0, width: side, height: side),
              from: .zero, operation: .copy, fraction: 1, respectFlipped: true,
              hints: [.interpolation: NSImageInterpolation.medium])
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.makeImage()
  }

  func reset() {
    cancelWarmup()
    cache.removeAll()
    textures.removeAllObjects()
    unavailable.removeAll()
  }
  func image(_ app: Icon) -> NSImage {
    if let cached = cache[app.id] { return cached }
    let icon: NSImage
    if let url = Library.url(app) {
      icon = NSWorkspace.shared.icon(forFile: url.path)
    } else {
      icon = NSWorkspace.shared.icon(for: .application)
      unavailable.insert(app.id)
    }
    icon.size = NSSize(width: 128, height: 128)
    cache[app.id] = icon
    return icon
  }
}
extension NSColor {
  static func bright(_ alpha: CGFloat) -> NSColor { NSColor(white: 1, alpha: alpha) }
  static func shade(_ alpha: CGFloat) -> NSColor { NSColor(white: 0, alpha: alpha) }
}
func rounded(_ rect: NSRect, _ radius: CGFloat, _ color: NSColor, border: NSColor? = nil) {
  let path = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)
  color.setFill()
  path.fill()
  if let border {
    border.setStroke()
    path.lineWidth = 0.8
    path.stroke()
  }
}
func caption(
  _ text: String, in rect: NSRect, font: NSFont, color: NSColor = .white, shadow: Bool = true,
  shadowAlpha: CGFloat = 0.85
) {
  let style = NSMutableParagraphStyle()
  style.alignment = .center
  style.lineBreakMode = .byTruncatingMiddle
  var attributes: [NSAttributedString.Key: Any] = [
    .font: font, .foregroundColor: color, .paragraphStyle: style,
  ]
  if shadow {
    let s = NSShadow()
    s.shadowBlurRadius = 3
    s.shadowOffset = NSSize(width: 0, height: -1)
    s.shadowColor = NSColor.shade(shadowAlpha)
    attributes[.shadow] = s
  }
  (text as NSString).draw(in: rect, withAttributes: attributes)
}
func picture(_ image: NSImage, in rect: NSRect, opacity: CGFloat = 1) {
  image.draw(
    in: rect, from: .zero, operation: .sourceOver, fraction: opacity, respectFlipped: true,
    hints: [.interpolation: NSImageInterpolation.high])
}

func paintTexture(_ cg: CGImage, in rect: CGRect, alpha: CGFloat = 1) {
  guard let context = NSGraphicsContext.current?.cgContext else { return }
  context.saveGState()
  context.translateBy(x: rect.minX, y: rect.maxY)
  context.scaleBy(x: 1, y: -1)
  context.interpolationQuality = .medium
  context.setAlpha(alpha)
  context.draw(cg, in: CGRect(origin: .zero, size: rect.size))
  context.restoreGState()
}
