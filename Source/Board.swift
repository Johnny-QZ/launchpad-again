import AppKit
import QuartzCore

final class Input: NSTextField {
  var escape: (() -> Void)?
  var submit: (() -> Void)?
  var navigate: ((UInt16) -> Void)?
  func handle(_ textView: NSTextView, _ s: Selector) -> Bool {
    switch NSStringFromSelector(s) {
    case "cancelOperation:": escape?()
    case "insertNewline:", "insertNewlineIgnoringFieldEditor:": submit?()
    case "moveUp:", "moveDown:", "moveLeft:", "moveRight:":
      if textView.hasMarkedText() { return false }
      let key = NSApp.currentEvent?.keyCode ?? 0
      if navigate != nil && (key > 124 || stringValue.isEmpty) {
        navigate?(key)
      } else {
        return false
      }
    default: return false
    }
    return true
  }
}
final class Board: NSView, NSTextFieldDelegate {
  override var isFlipped: Bool { true }
  override var acceptsFirstResponder: Bool { true }
  var layoutData: Layout
  let images = IconImages()
  private let labels = NSCache<NSString, CGImage>()
  let search = Input(), editor = Input()
  var folder: String?
  var folderMotion: FolderMotion?
  var folderLink: CADisplayLink?
  var pulseView: NSImageView?
  var pulseID: String?
  var page = 0, inner = 0, resultPage = 0
  var selected: Int?
  var textIndex = [String: String]()
  var query = ""
  var results = [Icon]()
  var onClose: (() -> Void)?
  var onMenu: (() -> NSMenu?)?
  var onLaunch: ((Icon) -> Void)?
  var onSave: ((Layout) -> Void)?
  var holding: Icon?
  var dragging: Icon?
  var lastPoint = CGPoint.zero, origin = CGPoint.zero
  var mergeID: String?, hoverID: String?
  var insertion: Int?
  var longPress: Timer?, hoverTimer: Timer?, edgeTimer: Timer?, jiggleTimer: Timer?
  var edge = 0
  var editing = false, option = false, renaming = false
  var jiggle: CGFloat = 0
  var offset: CGFloat = 0
  var slideTimer: Timer?
  var wheelRelease: Timer?
  var wheel: WheelPager?
  var swiping: Bool { wheel != nil }
  var metrics: Metrics { Metrics(size: bounds.size) }
  var searching: Bool { !query.isEmpty }
  func warmIcons() {
    let pages = layoutData.pages
    guard pages.indices.contains(page) else { return }
    let home = pages[page]
    let top = home.flatMap { $0.folder ? Array($0.children.prefix(9)) : [$0] }
    let rest = home.flatMap { Array($0.children.dropFirst(9)) }
    let others = pages.indices.filter { $0 != page }.flatMap { pages[$0] }.filter { !$0.folder }
    images.warm(top + rest + others)
  }
  var pageIndex: Int {
    get { searching ? resultPage : folder == nil ? page : inner }
    set {
      if searching {
        resultPage = newValue
      } else if folder == nil {
        page = newValue
      } else {
        inner = newValue
      }
    }
  }
  var deck: [[Icon]] {
    if searching {
      return stride(from: 0, to: max(1, results.count), by: 35).map {
        Array(results[$0..<min($0 + 35, results.count)])
      }
    }
    var arr = layoutData.contents(folder)
    if dragging != nil && folder == nil && (arr.last?.isEmpty == false) { arr.append([]) }
    return arr.isEmpty ? [[]] : arr
  }
  var visible: [Icon] {
    let list = deck
    return list.indices.contains(pageIndex) ? list[pageIndex] : []
  }
  var rows: Int { folder == nil ? 0 : max(1, ((deck.map(\.count).max() ?? 0) + 6) / 7) }
  var dotsY: CGFloat { folder == nil ? metrics.dotY : metrics.panel(rows).maxY + 17 }
  var folderTitle: FolderTitle? {
    guard let folder else { return nil }
    let name = renaming ? editor.stringValue : (layoutData.item(folder)?.name ?? "")
    return FolderTitle(name, above: metrics.panel(rows), editing: renaming)
  }
  init(layout: Layout, frame: NSRect) {
    labels.totalCostLimit = 12 * 1024 * 1024
    layoutData = layout
    super.init(frame: frame)
    wantsLayer = true
    appearance = NSAppearance(named: .darkAqua)
    for field in [search, editor] {
      field.isBezeled = false
      field.isBordered = false
      field.drawsBackground = false
      field.focusRingType = .none
      field.textColor = .white
      field.usesSingleLineMode = true
      field.isEditable = true
      field.delegate = self
      field.alignment = .center
      field.isAutomaticTextCompletionEnabled = false
      field.isHidden = true
      field.font = field === editor ? FolderTitle.font : .systemFont(ofSize: 13)
      addSubview(field)
    }
    search.alignment = .left
    search.escape = { [weak self] in self?.escapeKey() }
    search.submit = { [weak self] in self?.launchSelection() }
    search.navigate = { [weak self] in self?.navigate($0) }
    editor.escape = { [weak self] in self?.endName(false) }
    editor.submit = { [weak self] in self?.endName(true) }
  }
  required init?(coder: NSCoder) { fatalError() }
  override func layout() {
    super.layout()
    let r = metrics.search
    search.frame = NSRect(x: r.minX + 24, y: r.minY + 3, width: r.width - 46, height: 19)
    if renaming, let title = folderTitle { editor.frame = title.textFrame }
  }
  override func draw(_ dirtyRect: NSRect) {
    let m = metrics
    if window == nil {
      NSGradient(colors: [
        NSColor(red: 0.14, green: 0.28, blue: 0.37, alpha: 1),
        NSColor(red: 0.24, green: 0.44, blue: 0.51, alpha: 1),
        NSColor(red: 0.10, green: 0.16, blue: 0.18, alpha: 1),
      ])?.draw(in: bounds, angle: 72)
    }
    if let motion = folderMotion {
      drawFolderMotion(motion, metrics: m)
      return
    }
    if folder == nil {
      drawSearch(m.search)
    } else {
      NSColor.shade(0.12).setFill()
      bounds.fill()
      rounded(m.panel(rows), min(40, m.dim * 0.36), .bright(0.18), border: .bright(0.17))
      folderTitle?.draw()
    }
    let pp = deck
    let activeRows = rows
    let clipPages = folder != nil && offset != 0
    if clipPages {
      NSGraphicsContext.saveGraphicsState()
      let radius = min(40, m.dim * 0.36)
      NSBezierPath(roundedRect: m.panel(activeRows), xRadius: radius, yRadius: radius).addClip()
    }
    for p in pp.indices where abs(p - pageIndex) <= 1 {
      let x = CGFloat(p - pageIndex) * m.w + offset
      guard abs(x) < m.w else { continue }
      for (i, item) in pp[p].enumerated() where item.id != dragging?.id {
        var c = m.point(i, folderRows: activeRows)
        c.x += x
        if p == pageIndex, let insert = insertion, mergeID == nil, dragging != nil {
          let source = pp[p].firstIndex(where: { $0.id == dragging?.id }) ?? pp[p].count
          let delta = (i >= insert && i < source) ? 1 : (i > source && i <= insert) ? -1 : 0
          if i + delta < 35 {
            c = m.point(i + delta, folderRows: activeRows)
            c.x += x
          }
        }
        if item.id == pulseID { drawLabel(item, at: c, size: m.dim) }
        else { drawIcon(item, at: c, size: m.dim, selected: p == pageIndex && i == selected) }
      }
    }
    if clipPages { NSGraphicsContext.restoreGraphicsState() }
    if searching && results.isEmpty {
      caption(
        text("未找到结果", "No results"), in: NSRect(x: 0, y: m.h / 2 - 20, width: m.w, height: 48),
        font: .systemFont(ofSize: 25), color: .bright(0.86))
    }
    let atEdge = (pageIndex == 0 && offset > 0) || (pageIndex == pp.count - 1 && offset < 0)
    drawDots(count: pp.count, index: pageIndex, y: dotsY, offset: atEdge ? 0 : offset)
    if let moving = dragging {
      drawIcon(moving, at: lastPoint, size: m.dim * 1.12, selected: false, floating: true)
    }
  }
  private func drawDots(count: Int, index: Int, y: CGFloat, offset: CGFloat = 0) {
    let m = metrics
    if count > 1 {
      for i in 0..<count {
        let x = m.w / 2 + (CGFloat(i) - CGFloat(count - 1) / 2) * 17
        let amount = max(0, 1 - abs(CGFloat(i - index) + offset / m.w))
        NSColor.bright(0.38 + 0.6 * amount).setFill()
        NSBezierPath(ovalIn: NSRect(x: x - 3, y: y - 3, width: 6, height: 6)).fill()
      }
    }
  }

  private func fade(_ opacity: CGFloat, draw: () -> Void) {
    guard opacity > 0, let context = NSGraphicsContext.current?.cgContext else { return }
    if opacity >= 1 { draw(); return }
    context.saveGState()
    context.setAlpha(opacity)
    context.beginTransparencyLayer(auxiliaryInfo: nil)
    draw()
    context.endTransparencyLayer()
    context.restoreGState()
  }

  private func drawFolderMotion(_ motion: FolderMotion, metrics m: Metrics) {
    let t = motion.progress
    guard layoutData.pages.indices.contains(page), let pages = motion.item.pages,
          pages.indices.contains(motion.innerPage) else { return }
    // Keep the wallpaper fixed. Clear the other icons before the panel reaches full size.
    fade(1 - t * 2.1) {
      drawSearch(m.search)
      drawDots(count: layoutData.pages.count, index: page, y: m.dotY)
      for (i, icon) in layoutData.pages[page].enumerated() {
        let point = m.point(i)
        if i == motion.slot { drawLabel(icon, at: point, size: m.dim) }
        else { drawIcon(icon, at: point, size: m.dim, selected: false) }
      }
    }
    NSColor.shade(0.12 * t).setFill()
    bounds.fill()
    let panel = motion.panel(m)
    let radius = m.dim * 0.828 * 0.22 * (1 - t) + min(40, m.dim * 0.36) * t
    rounded(panel, radius, .bright(0.39 - 0.21 * t), border: .bright(0.24 - 0.07 * t))
    let apps = pages[motion.innerPage]
    if t < 0.22 {
      let mini = m.dim * 0.828 * 0.266 * (1 + 2 * t)
      for (i, app) in pages[0].prefix(9).enumerated() {
        let x = panel.midX + CGFloat(i % 3 - 1) * mini * 1.06
        let y = panel.midY + CGFloat(i / 3 - 1) * mini * 1.06
        let rect = CGRect(x: x - mini/2, y: y - mini/2, width: mini, height: mini)
        images.paint(app, in: rect, alpha: 1 - t / 0.22)
      }
    }
    let visible = min(1, max(0, (t - 0.14) / 0.36))
    if visible > 0 {
      for (i, app) in apps.enumerated() {
        images.paint(app, in: motion.child(i, m), alpha: visible)
      }
    }
    fade((t - 0.68) / 0.32) {
      let dy = panel.minY - m.panel(motion.rows).minY
      FolderTitle(motion.item.name, above: m.panel(motion.rows).offsetBy(dx: 0, dy: dy)).draw()
      drawDots(count: pages.count, index: motion.innerPage, y: panel.maxY + 17)
      for (i, app) in apps.enumerated() {
        let frame = motion.child(i, m)
        drawLabel(app, at: CGPoint(x: frame.midX, y: frame.midY), size: frame.width)
      }
    }
  }
  private func drawSearch(_ r: NSRect) {
    rounded(r, Metrics.fieldRadius, .bright(0.115), border: .bright(0.42))
    let x = r.midX + (search.isHidden ? (Language.chinese ? -17 : -26) : -95)
    let y = r.midY - 1
    NSColor.bright(0.85).setStroke()
    let lens = NSBezierPath(ovalIn: NSRect(x: x - 4, y: y - 4, width: 8, height: 8))
    lens.move(to: CGPoint(x: x + 3, y: y + 3))
    lens.line(to: CGPoint(x: x + 6.5, y: y + 6.5))
    lens.lineWidth = 1.5
    lens.lineCapStyle = .round
    lens.stroke()
    if search.isHidden {
      caption(
        text("搜索", "Search"), in: NSRect(x: r.midX - 19, y: r.minY + 3, width: 55, height: 20),
        font: .systemFont(ofSize: 13), color: .bright(0.92), shadow: false)
    } else if searching {
      rounded(NSRect(x: r.maxX - 19, y: r.midY - 6.5, width: 13, height: 13), 6.5, .bright(0.72))
      caption(
        "×", in: NSRect(x: r.maxX - 20, y: r.midY - 9, width: 15, height: 17),
        font: .systemFont(ofSize: 13, weight: .semibold), color: .shade(0.65), shadow: false)
    }
  }
  func drawIcon(
    _ app: Icon, at point: CGPoint, size s: CGFloat, selected: Bool, floating: Bool = false
  ) {
    let r = NSRect(x: point.x - s / 2, y: point.y - s / 2, width: s, height: s)
    if app.id == mergeID || selected {
      rounded(r.insetBy(dx: -3, dy: -3), s * 0.22, .bright(0.26), border: .bright(0.3))
    }
    let shaking = (editing || option) && !floating && !searching
    NSGraphicsContext.saveGraphicsState()
    if shaking {
      var t = AffineTransform()
      t.translate(x: point.x, y: point.y)
      t.rotate(byDegrees: sin(jiggle + CGFloat(app.id.utf8.first ?? 0)) * 1.6)
      t.translate(x: -point.x, y: -point.y)
      (t as NSAffineTransform).concat()
    }
    let alpha: CGFloat = app.id == holding?.id && !floating ? 0.58 : floating ? 0.84 : 1
    if let tiles = app.pages?.first {
      let rect = r.insetBy(dx: s * 0.086, dy: s * 0.086)
      rounded(rect, rect.width * 0.22, .bright(0.39 * alpha), border: .bright(0.24))
      let mini = rect.width * 0.266
      for (k, child) in tiles.prefix(9).enumerated() {
        let x = rect.midX + CGFloat(k % 3 - 1) * mini * 1.06
        let y = rect.midY + CGFloat(k / 3 - 1) * mini * 1.06
        let tile = NSRect(x: x - mini / 2, y: y - mini / 2, width: mini, height: mini)
        if folderMotion != nil || offset != 0 { images.paint(child, in: tile, alpha: alpha) }
        else { picture(images.image(child), in: tile, opacity: alpha) }
      }
    } else if folderMotion != nil || offset != 0 {
      images.paint(app, in: r, alpha: alpha)
    } else {
      let image = images.image(app)
      picture(image, in: r, opacity: images.unavailable.contains(app.id) ? 0.35 : alpha)
    }
    if shaking && !app.folder {
      let b = deleteRect(point)
      rounded(b, b.width / 2, .bright(0.94), border: .shade(0.12))
      caption(
        "×", in: b.offsetBy(dx: 0, dy: -1), font: .systemFont(ofSize: 15, weight: .medium),
        color: .shade(0.85), shadow: false)
    }
    NSGraphicsContext.restoreGraphicsState()
    if !floating { drawLabel(app, at: point, size: s) }
  }
  private func drawLabel(_ app: Icon, at point: CGPoint, size: CGFloat) {
    let m = metrics
    let label = NSRect(x: point.x - m.stepX / 2 + 4, y: point.y + size / 2 - 1,
                       width: m.stepX - 8, height: m.label + 9)
    let font = NSFont.systemFont(ofSize: m.label, weight: .regular)
    if folderMotion == nil && offset == 0 {
      caption(app.name, in: label, font: font)
      return
    }
    let key = "\(m.stepX)/\(m.label)/\(app.name)" as NSString
    let box = label.insetBy(dx: -4, dy: -5)
    if let image = labels.object(forKey: key) {
      paintTexture(image, in: box)
      return
    }
    // Rasterize the title and its shadow once at Retina scale.
    let w = Int(ceil(box.width * 2)), h = Int(ceil(box.height * 2))
    guard w > 0, h > 0, let bitmap = CGContext(data: nil, width: w, height: h,
      bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else {
      caption(app.name, in: label, font: font)
      return
    }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(cgContext: bitmap, flipped: true)
    bitmap.translateBy(x: 0, y: CGFloat(h))
    bitmap.scaleBy(x: CGFloat(w) / box.width, y: -CGFloat(h) / box.height)
    caption(app.name, in: CGRect(x: 4, y: 5, width: label.width, height: label.height), font: font)
    NSGraphicsContext.restoreGraphicsState()
    if let image = bitmap.makeImage() {
      labels.setObject(image, forKey: key, cost: image.bytesPerRow * h)
      paintTexture(image, in: box)
    }
  }
  func deleteRect(_ p: CGPoint) -> NSRect {
    let d = metrics.dim * 0.39
    return NSRect(x: p.x - d - 9, y: p.y - d - 9, width: 18, height: 18)
  }
}
