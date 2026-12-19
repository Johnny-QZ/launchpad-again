import AppKit
import QuartzCore

// Progress always runs from the tile (0) to the full panel (1), even in reverse.
struct FolderMotion {
  let item: Icon
  let slot: Int
  let innerPage: Int
  let start: CGFloat
  let target: CGFloat
  let time: CFTimeInterval
  var progress: CGFloat
  var duration: Double { (target == 1 ? 0.29 : 0.26) * sqrt(Double(abs(target - start))) }

  init(item: Icon, slot: Int, innerPage: Int, start: CGFloat, opening: Bool, time: Double) {
    self.item = item
    self.slot = slot
    self.innerPage = innerPage
    self.start = start
    self.target = opening ? 1 : 0
    self.time = time
    self.progress = start
  }

  func value(at now: Double) -> CGFloat {
    guard duration > 0, now < time + duration else { return target }
    let t = CGFloat(max(0, (now - time) / duration))
    let eased = t * t * (3 - 2 * t) + 1.15 * t * (1 - t) * (1 - t)
    return start + (target - start) * eased
  }

  var rows: Int { max(1, ((item.pages?.map(\.count).max() ?? 0) + 6) / 7) }
  func panel(_ m: Metrics) -> CGRect {
    let from = m.point(slot)
    let to = m.panel(rows)
    let side = m.dim * 0.828
    let w = side + progress * (to.width - side)
    let h = side + progress * (to.height - side)
    return CGRect(x: from.x + (to.midX - from.x) * progress - w/2,
                  y: from.y + (to.midY - from.y) * progress - h/2, width: w, height: h)
  }

  func child(_ i: Int, _ m: Metrics) -> CGRect {
    // Fit the full grid inside the moving panel without crossing neighboring paths.
    let current = panel(m)
    let full = m.panel(rows)
    let xScale = current.width / full.width
    let yScale = current.height / full.height
    let target = m.point(i, folderRows: rows)
    let side = m.dim * min(xScale, yScale)
    let x = current.midX + (target.x - full.midX) * xScale
    let y = current.midY + (target.y - full.midY) * yScale
    return CGRect(x: x - side/2, y: y - side/2, width: side, height: side)
  }
}

extension Board {
  func endFolderMotion() {
    folderLink?.invalidate()
    folderLink = nil
    if folderMotion != nil {
      folderMotion = nil
      needsDisplay = true
    }
  }

  func animateFolder(_ item: Icon, opening: Bool) {
    let previous = folderMotion
    endFolderMotion()
    guard dragging == nil, !editing, !option, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
          let host = window, host.isVisible, let screen = host.screen,
          layoutData.pages.indices.contains(page),
          let slot = layoutData.pages[page].firstIndex(where: { $0.id == item.id }) else { return }
    let reversing = previous.flatMap { $0.item.id == item.id ? $0 : nil }
    let start = reversing?.progress ?? (opening ? 0 : 1)
    let inside = reversing?.innerPage ?? (opening ? 0 : inner)
    let motion = FolderMotion(item: item, slot: slot, innerPage: inside, start: start,
                              opening: opening, time: CACurrentMediaTime())
    guard motion.duration > 0.008 else { return }
    folderMotion = motion
    let link = screen.displayLink(target: self, selector: #selector(folderTick(_:)))
    folderLink = link
    link.add(to: .main, forMode: .common)
    DispatchQueue.main.asyncAfter(deadline: .now() + motion.duration + 0.12) { [weak self, weak link] in
      guard let self, let link, self.folderLink === link else { return }
      self.endFolderMotion()
    }
  }

  @objc private func folderTick(_ sender: CADisplayLink) {
    guard sender === folderLink, let motion = folderMotion else { return }
    let next = motion.value(at: sender.targetTimestamp)
    if next == motion.target { endFolderMotion(); return }
    folderMotion?.progress = next
    needsDisplay = true
  }
}
