import AppKit

@main enum FolderWheel {
  static func require(_ condition: Bool, _ reason: String = "", line: Int = #line) {
    if !condition { print("FAIL \(line) \(reason)"); exit(1) }
  }
  static func main() throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let seed = Fixtures.layout(extraPage: true)
    let board = Board(layout: seed, frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
    let original = board.layoutData
    let host = Panel.overlay(board.bounds)
    host.contentView = board
    host.pagingBoard = board
    let index = seed.pages[0].firstIndex { ($0.pages?.count ?? 0) > 1 }!
    let group = seed.pages[0][index]
    func scroll(_ x: CGFloat, _ y: CGFloat, _ phase: NSEvent.Phase, _ time: Double, invert: Bool = false) {
      board.handleScroll(dx: x, dy: y, precise: true, phase: phase, inverted: invert, at: time)
    }
    func notch(_ dy: Int32, _ time: Double) {
      let cg = CGEvent(scrollWheelEvent2Source: nil, units: .line, wheelCount: 1, wheel1: dy, wheel2: 0, wheel3: 0)!
      cg.timestamp = UInt64(time * 1_000_000_000)
      let ev = NSEvent(cgEvent: cg)!
      host.sendEvent(ev)
    }
    require(seed.pages.count >= 3)
    func wait(_ duration: TimeInterval) {
      RunLoop.main.run(until: Date().addingTimeInterval(duration))
    }
    if !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      scroll(60, 0, .began, 0.01)
      let pull = board.offset
      require(pull > 0 && pull < 30 && board.page == 0)
      scroll(60, 0, .changed, 0.02)
      let held = board.offset
      require(held > pull && held < 2 * pull, "increasing resistance")
      wait(0.45)
      require(board.offset == held && board.wheelRelease == nil && board.slideTimer == nil,
              "no return while still touching")
      scroll(-60, 0, .changed, 0.5)
      require(board.offset == pull, "follows finger back")
      scroll(0, 0, .ended, 0.51)
      wait(0.09)
      require(board.offset > 0 && board.offset < pull)
      wait(0.24)
      require(board.page == 0 && board.offset == 0)
      board.page = seed.pages.count - 1
      scroll(-120, 0, .began, 0.54)
      require(board.offset == -held)
      scroll(0, 0, .cancelled, 0.55)
      wait(0.32)
      require(board.offset == 0 && board.page == seed.pages.count - 1)
      notch(-1, 0.58)
      wait(0.11)
      let first = board.offset
      require(first < 0 && board.page == seed.pages.count - 1)
      notch(-1, 0.69)
      wait(0.10)
      require(board.offset < first && board.wheelRelease != nil, "wheel holds during burst")
      wait(0.40)
      require(board.offset == 0 && board.wheelRelease == nil && board.page == seed.pages.count - 1)
      board.page = 0
      scroll(0, -60, .began, 0.75, invert: true)
      require(board.offset == pull && board.wheelRelease == nil)
      scroll(0, 0, .ended, 0.8, invert: true)
      board.stopSlide()
      board.open(group)
      scroll(60, 0, .began, 0.85)
      require(board.offset == pull && board.inner == 0)
      board.stopSlide()
      board.inner = 1
      scroll(-60, 0, .began, 0.9)
      require(board.offset == -pull && board.inner == 1)
      board.closeFolder()
      require(board.offset == 0 && !board.swiping && board.layoutData == original)
      print("PASS held edge, release, cancel, wheel burst, natural scroll and folder bounds")
    }
    let animate = !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    notch(-1, 1)
    require(board.page == 0 && (!animate || board.offset < 0), "ordinary wheel previews")
    let pending = board.wheelRelease
    notch(-1, 1.055)
    require(board.page == 0 && pending?.isValid == false && board.wheelRelease != nil, "wheel burst holds")
    wait(0.67)
    require(board.page == 1 && board.offset == 0, "one page on idle")
    notch(-1, 1.7)
    notch(1, 1.74)
    wait(0.67)
    require(board.page == 1 && board.offset == 0, "reverse wheel to cancel")

    scroll(0,-15,.began,2,invert:true)
    require(board.page == 1 && (!animate || board.offset > 0), "natural scroll preview")
    scroll(0,-14,.changed,2.01,invert:true)
    require(board.page == 1)
    scroll(0,0,.ended,2.02,invert:true)
    require(board.page == 0, "short, quick flick")
    board.stopSlide()
    scroll(0,-16,.changed,3)
    for i in 1...25 { scroll(0,-25,.changed,3+Double(i)/100) }
    require(board.page == 0 && (!animate || board.offset < -1000), "no early commit")
    scroll(0,0,.ended,3.27)
    require(board.page == 1, "phased precise wheel")
    board.stopSlide()
    scroll(0,0,.began,4)
    scroll(85,0,.changed,4.02)
    require((!animate || board.offset > 0) && board.page == 1)
    scroll(0,0,.ended,4.08)
    require(board.page == 0, "trackpad horizontal")
    board.stopSlide()

    scroll(-12, 1, .began, 5)
    let firstStep = board.offset
    scroll(-36, 2, .changed, 5.3)
    require(!animate || abs(board.offset - firstStep * 4) < 0.01, "tracks distance")
    scroll(-190, 0, .changed, 5.6)
    let held = board.offset
    wait(0.4)
    require(board.page == 0 && board.offset == held && board.wheelRelease == nil)
    scroll(0,0,.ended,6.01)
    require(board.page == 1 && (!animate || abs(board.offset - board.bounds.width - held) < 0.01),
            "release preserves visible positions")
    wait(0.38)
    require(board.offset == 0 && !board.swiping)
    scroll(15, 0, .began, 6.5)
    scroll(0,0,.ended,6.9)
    require(board.page == 1, "small move after pause")
    board.stopSlide()
    scroll(200,0,.began,7)
    scroll(-195,0,.changed,7.3)
    scroll(0,0,.ended,7.5)
    require(board.page == 1, "drag back cancels")
    board.stopSlide()
    scroll(0, 120, .began, 8)
    let verticalHold = board.offset
    wait(0.35)
    require(board.page == 1 && (!animate || verticalHold > 0) && board.offset == verticalHold)
    scroll(0,0,.ended,8.4)
    require(board.page == 0)
    board.stopSlide()
    scroll(-30, 0, [], 9)
    require(board.page == 0)
    wait(0.67)
    require(board.page == 1, "phase-less precise wheel")
    board.page = 0
    board.open(group)
    scroll(0,-90,.began,10)
    require(board.page == 0 && board.inner == 0 && (!animate || board.offset < 0))
    scroll(0,0,.ended,10.5)
    require(board.page == 0 && board.inner == 1)
    board.stopSlide()
    notch(1,11)
    require(board.inner == 1)
    wait(0.67)
    require(board.inner == 0 && board.folder == group.id)
    board.stopSlide()
    print("PASS slow and held drags, release continuity, reverse, flick, idle, horizontal, vertical and folder paging")
    for icon in seed.all { board.images.texture(icon) }
    for (i,item) in seed.pages[0].enumerated() where item.folder {
      for inner in item.pages!.indices {
        let m = board.metrics
        var fx = FolderMotion(item:item,slot:i,innerPage:inner,start:0,opening:true,time:0)
        require(abs(fx.panel(m).midX - m.point(i).x)<0.01)
        var previous:CGFloat = -1
        for j in 0...40 {
          let t = fx.value(at: Double(j) / 40 * fx.duration)
          require(t >= previous && t <= 1)
          previous = t
          fx.progress = t
          let closing = FolderMotion(item:item,slot:i,innerPage:inner,start:t,opening:false,time:0)
          require(abs(closing.value(at:0)-t)<0.001 && closing.value(at:0.4)==0)
          for j in item.pages![inner].indices {
            let tile = fx.child(j,m)
            require(fx.panel(m).insetBy(dx:-1,dy:-1).contains(tile), "tile \(j) outside panel")
          }
        }
        require(abs(fx.panel(m).width - m.panel(fx.rows).width)<0.01)
      }
    }
    print("PASS folder trajectories, miniatures, all rows and page sizes, reversal")
    var fx = FolderMotion(item:group,slot:index,innerPage:0,start:0,opening:true,time:0)
    let start = CACurrentMediaTime()
    var times = [Double]()
    var frames = Set<Data>()
    for i in 0...20 {
    let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:1280,pixelsHigh:720,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!

      fx.progress = CGFloat(i)/20
      board.folderMotion = fx
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = NSGraphicsContext(cgContext:ctx.cgContext,flipped:true)
      var transform = AffineTransform()
      transform.translate(x:0,y:720)
      transform.scale(x:1,y:-1)
      (transform as NSAffineTransform).concat()
      NSColor(red:0.15,green:0.31,blue:0.36,alpha:1).setFill()
      board.bounds.fill()
      let t0 = CACurrentMediaTime()
      board.draw(board.bounds)
      times.append(CACurrentMediaTime() - t0)
      NSGraphicsContext.restoreGraphicsState()
      if [0,8,17,20].contains(i) {
        let image = rep.representation(using:.png,properties:[:])!
        frames.insert(image)
        try image.write(to:URL(fileURLWithPath:"Build/FolderMotion-\(i).png"))
      }
    }
    print("render ms per frame",times.map { Int($0 * 1000) })
    require(frames.count == 4, "frames did not change")
    board.endFolderMotion()
    board.escapeKey()
    require(board.folder == nil && board.folderLink == nil && board.layoutData == original && !host.isVisible)
    print("PASS 21 hidden frames, including PNG export in", CACurrentMediaTime()-start)
    func bounce(_ index: Int) {
      let icon = board.visible[index]
      let expected = board.metrics.point(index, folderRows: board.rows)
      board.pulseIcon(icon)
      guard let view = board.pulseView, let layer = view.layer else {
        require(NSWorkspace.shared.accessibilityDisplayShouldReduceMotion, "pulse missing"); return
      }
      require(board.pulseID == icon.id && layer.animation(forKey: "appLaunch") != nil)
      require(abs(view.frame.midX - expected.x) < 0.5 && abs(view.frame.midY - expected.y) < 0.5)
      let pulse = IconPulse.animation(for: layer)
      let transforms = (pulse.values as! [NSValue]).map { CATransform3DGetAffineTransform($0.caTransform3DValue) }
      require(transforms.first!.isIdentity && transforms.last!.isIdentity)
      require(transforms[1].a < 1 && transforms[2].a > 1)
      let center = CGPoint(x:(0.5 - layer.anchorPoint.x) * layer.bounds.width,
                           y:(0.5 - layer.anchorPoint.y) * layer.bounds.height)
      for t in transforms {
        let c = center.applying(t)
        require(hypot(c.x-center.x,c.y-center.y) < 0.0001)
      }
      board.reset()
      require(board.pulseView == nil && view.superview == nil)
    }
    let indexOfApp = board.visible.firstIndex { !$0.folder }!
    let name = board.visible[indexOfApp].name
    bounce(indexOfApp)
    board.open(group)
    board.inner = 1
    bounce(1)
    board.applySearch(name)
    bounce(0)
    print("PASS icon press, spring, centering, cleanup: home, folder page 2, search")
  }
}
