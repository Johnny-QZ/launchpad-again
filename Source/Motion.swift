import AppKit
import QuartzCore

// 0 = desktop, 1 = fully open. Both gesture and keyboard use the same geometry.
struct Reveal {
  let progress: CGFloat
  init(_ value: CGFloat) { progress = min(1, max(0, value)) }
  var opacity: CGFloat { min(1, progress * 1.16) }
  var scale: CGFloat { 1 + 0.36 * (1 - progress) }
  func transform(size: CGSize, anchor: CGPoint) -> CGAffineTransform {
    CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
      tx: (0.5 - anchor.x) * size.width * (1 - scale),
      ty: (0.5 - anchor.y) * size.height * (1 - scale))
  }
  func apply(to layer: CALayer) {
    layer.setAffineTransform(transform(size: layer.bounds.size, anchor: layer.anchorPoint))
  }
}

struct Settle {
  let start: CGFloat
  let end: CGFloat
  let time: Double
  let duration: Double
  let velocity: CGFloat

  init(from: CGFloat, to: CGFloat, at timestamp: Double, speed: CGFloat? = nil) {
    start = from
    end = to
    time = timestamp
    let distance = abs(end - start)
    duration = (end > start ? 0.275 : 0.235) * sqrt(Double(distance))
    // Cubic Hermite, always land at rest. Limit the tangent to avoid overshooting.
    if let speed, distance > 0 {
      velocity = min(3, max(0, speed * CGFloat(duration) / (end - start)))
    } else {
      velocity = end > start ? 1.95 : 0.48
    }
  }
  func value(at timestamp: Double) -> CGFloat {
    if duration == 0 || timestamp >= time + duration { return end }
    let t = CGFloat(max(0, (timestamp - time) / duration))
    let amount = t * t * (3 - 2*t) + velocity * t * (1-t) * (1-t)
    return start + (end-start) * amount
  }
}

final class Scrim: NSView {
  override var isFlipped: Bool { true }
  var wallpaper: NSImage? { didSet { needsDisplay = true } }
  override func draw(_ dirtyRect: NSRect) {
    if let wallpaper {
      picture(wallpaper, in: bounds)
    } else {
      NSGradient(colors: [NSColor(calibratedRed: 0.19, green: 0.28, blue: 0.36, alpha: 1),
                          NSColor(calibratedRed: 0.10, green: 0.16, blue: 0.23, alpha: 1)])?
        .draw(in: bounds, angle: 72)
    }
    NSColor.shade(wallpaper == nil ? 0.36 : 0.31).setFill()
    bounds.fill()
  }
}

// Resolve the backdrop once before ordering the window in. Reuse it for the entire
// presentation, including reversals, rather than swapping images during a gesture.
final class DesktopBackdrop {
  private var key: String?
  private var cached: NSImage?
  func image(for screen: NSScreen) -> NSImage? {
    let url = NSWorkspace.shared.desktopImageURL(for: screen)
    let size = screen.frame.size
    let stamp = (try? url?.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    let source = (url?.path ?? "") + NSStringFromSize(size) + String(stamp?.timeIntervalSince1970 ?? 0)
    if source != key {
      cached = Background.prepare(url, size: size)
      key = source
    }
    return cached
  }
}

// Keep the artwork centered even on an AppKit layer whose anchor is the origin.
enum IconPulse {
  static let duration: CFTimeInterval = 0.205
  static let scales: [CGFloat] = [1, 0.89, 1.075, 0.986, 1]
  static func animation(for layer: CALayer) -> CAKeyframeAnimation {
    let pulse = CAKeyframeAnimation(keyPath: "transform")
    pulse.duration = duration
    pulse.keyTimes = [0, 0.22, 0.54, 0.81, 1]
    pulse.values = scales.map { scale -> NSValue in
      let dx = (0.5 - layer.anchorPoint.x) * layer.bounds.width
      let dy = (0.5 - layer.anchorPoint.y) * layer.bounds.height
      let transform = CGAffineTransform(a: scale, b: 0, c: 0, d: scale,
                                        tx: dx * (1 - scale), ty: dy * (1 - scale))
      return NSValue(caTransform3D: CATransform3DMakeAffineTransform(transform))
    }
    pulse.timingFunctions = [.easeOut, .easeInEaseOut, .easeInEaseOut, .easeOut]
      .map { CAMediaTimingFunction(name: $0) }
    return pulse
  }
}

extension Board {
  func clearIconPulse() {
    guard let pulse = pulseView else { return }
    pulse.removeFromSuperview()
    pulseView = nil
    pulseID = nil
    needsDisplay = true
  }
  func pulseIcon(_ item: Icon) {
    endFolderMotion()
    clearIconPulse()
    guard !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
          let index = visible.firstIndex(where: { $0.id == item.id }) else { return }
    stopSlide()
    let center = metrics.point(index, folderRows: rows)
    let side = metrics.dim
    let view = NSImageView(frame: NSRect(x: center.x - side/2, y: center.y - side/2,
                                        width: side, height: side))
    view.image = images.image(item)
    view.imageScaling = .scaleProportionallyUpOrDown
    view.wantsLayer = true
    addSubview(view)
    guard let layer = view.layer else { view.removeFromSuperview(); return }
    pulseID = item.id
    pulseView = view
    needsDisplay = true
    layer.add(IconPulse.animation(for: layer), forKey: "appLaunch")
  }
}
