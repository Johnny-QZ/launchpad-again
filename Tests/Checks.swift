import AppKit

@main enum Checks {
  static func main() throws {
    precondition(Launcher.startInBackground(login: true, arguments: ["LaunchpadAgain"]))
    precondition(Launcher.startInBackground(login: false, arguments: ["LaunchpadAgain", "--standby"]))
    precondition(!Launcher.startInBackground(login: false, arguments: ["LaunchpadAgain"]))
    print("PASS login, standby and intentional open")
    let seed = Fixtures.layout()
    let dirs = seed.top.filter(\.folder)
    let ids = Set(seed.all.map(\.id))
    precondition(seed.valid && seed.pages.count == 2)
    var x = seed
    x.reconcile(seed.all)
    precondition(x == seed)
    let a = x.pages[0][0]
    let b = x.pages[0][1]
    x.merge(a.id, onto: b.id)
    let group = x.top[0]
    precondition(group.children == [b, a])
    x.rename(group.id, to: "工具")
    precondition(x.top[0].name == "工具")
    x.move(a.id, into: nil, page: 1, slot: 1)
    x.move(b.id, into: nil, page: 1, slot: 2)
    precondition(x.pages[1][1] == a && x.pages[1][2] == b && x.item(group.id) == nil)
    x.move(a.id, into: dirs[1].id, page: 0, slot: 5)
    precondition(x.contents(dirs[1].id).map(\.count) == [35, 1])
    x.move(a.id, into: nil, page: 2, slot: 0)
    precondition(x.valid && Set(x.all.map(\.id)) == ids)
    x.move(dirs[1].id, into: dirs[2].id, page: 0, slot: 0)
    precondition(x.top.contains { $0.id == dirs[1].id })
    try Library.save(x, to: URL(fileURLWithPath: "Build/test.json"))
    let roundTrip = try Library.load(URL(fileURLWithPath: "Build/test.json"))
    precondition(roundTrip == x)
    for n in 0..<400 {
      let node = x.all[(17 * n + 47) % seed.all.count]
      let dest = x.top[(7 * n) % x.top.count]
      if n % 3 == 0 {
        x.merge(node.id, onto: dest.id)
      } else {
        x.move(node.id, into: nil, page: n % 2, slot: n % 35)
      }
      precondition(x.valid && Set(x.all.map(\.id)) == ids)
    }
    var gesture = Spread()
    precondition(gesture.feed(0.4, at: 4) == nil)
    let part = gesture.feed(0.34, at: 4.10)!
    let more = gesture.feed(0.29, at: 4.20)!
    precondition(part.inward && part.progress > 0.1 && more.progress > part.progress)
    precondition(gesture.feed(0.37, at: 4.26)!.progress < part.progress)
    let cancel = gesture.feed(0, at: 4.29)!
    precondition(cancel.ended && !cancel.commits)
    precondition(gesture.feed(0, at: 4.3) == nil)
    precondition(gesture.feed(0.4, at: 5) == nil && gesture.feed(0.24, at: 5.2)!.progress > 0.9)
    precondition(gesture.feed(0, at: 5.3)!.commits)
    precondition(gesture.feed(0.15, at: 6) == nil && !gesture.feed(0.30, at: 6.1)!.inward)
    precondition(gesture.feed(0, at: 6.2)!.commits)
    precondition(gesture.feed(0.30, at: 7) == nil && gesture.feed(0.29, at: 7.1) == nil)
    precondition(gesture.feed(0.19, at: 7.2, fingers: 5) == nil && gesture.feed(0, at: 7.3) == nil)
    precondition(gesture.feed(0.3, at: 8) == nil && gesture.feed(0.247, at: 8.04) != nil)
    precondition(gesture.feed(0, at: 8.05)!.commits)
    for start: CGFloat in [0,0.21,0.62,1] {
      for end: CGFloat in [0,1] {
        for v: CGFloat? in [nil,0,-4,7] {
          let curve = Settle(from: start, to: end, at: 0, speed: v)
          var prev = start
          for i in 0...120 {
            let x = curve.value(at: Double(i)/120)
            precondition((x-prev)*(end-start) >= -0.000001 && (0...1).contains(x))
            prev = x
            let frame = Reveal(x)
            for anchor in [CGPoint.zero, CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0, y: 1)] {
              let sz = CGSize(width: 1512, height: 982)
              let center = CGPoint(x: sz.width*(0.5-anchor.x), y: sz.height*(0.5-anchor.y))
              let q = center.applying(frame.transform(size: sz, anchor: anchor))
              precondition(abs(q.x-center.x) < 0.001 && abs(q.y-center.y) < 0.001)
            }
          }
          precondition(prev == end)
        }
      }
    }
    print("PASS frame trajectories, flick, reversal, anchor and finger changes")
    precondition(!TriggerPolicy.replacesSystem(15) && TriggerPolicy.replacesSystem(27))
    for size in [
      CGSize(width: 1280, height: 720), CGSize(width: 1512, height: 982),
      CGSize(width: 2560, height: 1440), CGSize(width: 1024, height: 768),
    ] {
      let m = Metrics(size: size)
      let title = FolderTitle(String(repeating: "长文件夹名", count: 24), above: m.panel(5))
      precondition(title.outline.bounds.width <= m.panel(5).width * 0.8 + 0.1)
      precondition(
        m.first - m.dim / 2 >= m.search.maxY && m.dotY < size.height && title.outline.bounds.minY > 0
          && m.panel(5).maxY < size.height)
    }
    print("PASS layout, gestures, shortcuts and grid")
    guard CommandLine.arguments.contains("--render") else { return }
    let app = NSApplication.shared
    app.setActivationPolicy(.prohibited)
    let board = Board(layout: seed, frame: NSRect(x: 0, y: 0, width: 1280, height: 720))
    for icon in seed.all { _ = board.images.image(icon) }
    precondition(board.images.unavailable.count == seed.all.count)
    func render(_ file: String) throws {
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 720, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0)!
      NSGraphicsContext.saveGraphicsState()
      let context = NSGraphicsContext(bitmapImageRep: rep)!
      NSGraphicsContext.current = NSGraphicsContext(cgContext: context.cgContext, flipped: true)
      var t = AffineTransform()
      t.translate(x: 0, y: 720)
      t.scale(x: 1, y: -1)
      (t as NSAffineTransform).concat()
      board.draw(board.bounds)
      NSGraphicsContext.restoreGraphicsState()
      try rep.representation(using: .png, properties: [:])!.write(
        to: URL(fileURLWithPath: "Build/" + file + ".png"))
    }
    try render("Grid")
    board.open(dirs[0])
    board.inner = 1
    precondition(board.visible.count == Fixtures.secondPageCount)
    try render("Folder")
    board.handleScroll(dx: 275, dy: 0, precise: true, phase: .began, inverted: false, at: 1)
    try render("FolderDrag")
    board.stopSlide()
    board.closeFolder()
    board.applySearch("beiwanglu")
    precondition(board.results.contains { $0.name == "备忘录" })
    board.clearSearch()
    board.applySearch("记录不存在的随机长句")
    precondition(board.results.isEmpty)
    board.reset()
    var called = false
    board.onLaunch = { _ in called = true }
    board.launchSelection()
    precondition(called)
    let win = Panel.overlay(board.bounds)
    precondition(win.styleMask.contains(.nonactivatingPanel) && !win.hidesOnDeactivate)
    precondition(win.canBecomeKey && !win.canBecomeMain)
    let canvas = NSView(frame: board.bounds)
    canvas.wantsLayer = true
    win.contentView = canvas
    let stage = NSView(frame: board.bounds)
    stage.wantsLayer = true
    canvas.addSubview(stage)
    let scrim = Scrim(frame: board.bounds)
    scrim.wantsLayer = true
    stage.addSubview(scrim)
    stage.addSubview(board)
    let launcher = Launcher()
    launcher.stage = stage
    launcher.scrim = scrim
    if let screen = NSScreen.main {
      scrim.wallpaper = launcher.background.image(for: screen)
      precondition(launcher.background.image(for: screen) === scrim.wallpaper)
    }
    let wallpaper = scrim.wallpaper
    launcher.panel = win
    launcher.board = board
    let originalBounds = board.bounds
    for i in (0...32).map({ $0 }) + (0...32).reversed() {
      let pct = CGFloat(i)/32
      launcher.apply(pct)
      let actual = board.layer!.affineTransform()
      precondition(abs(actual.a - Reveal(pct).scale) < 0.0001 && board.bounds == originalBounds)
      precondition(abs(stage.alphaValue - Reveal(pct).opacity) < 0.01 && !win.isVisible)
      precondition(win.alphaValue == 1 && scrim.wallpaper === wallpaper)
      precondition(scrim.layer!.affineTransform().isIdentity)
      precondition(stage.layer!.animationKeys()?.isEmpty ?? true)
    }
    launcher.apply(1)
    precondition(board.layer!.affineTransform().isIdentity)
    print("PASS offscreen panel 66 frames")
    win.makeFirstResponder(board)
    precondition(!win.isVisible)
    let m = board.metrics
    func send(_ type: NSEvent.EventType, _ at: CGPoint) {
      let e = NSEvent.mouseEvent(
        with: type, location: board.convert(at, to: nil), modifierFlags: [],
        timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: win.windowNumber,
        context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
      switch type {
      case .leftMouseDown: board.mouseDown(with: e)
      case .leftMouseDragged: board.mouseDragged(with: e)
      case .leftMouseUp: board.mouseUp(with: e)
      default: break
      }
    }
    let folderPos = m.point(2)
    send(.leftMouseDown, m.point(0))
    send(.leftMouseDragged, folderPos)
    send(.leftMouseUp, folderPos)
    precondition(board.layoutData.parent(a.id) == dirs[0].id)
    send(.leftMouseDown, m.point(1))
    send(.leftMouseUp, m.point(1))
    precondition(board.folder == dirs[0].id)
    board.inner = 1
    let pos = m.point(Fixtures.secondPageCount, folderRows: board.rows)
    send(.leftMouseDown, pos)
    send(.leftMouseDragged, CGPoint(x: 640, y: 8))
    send(.leftMouseDragged, m.point(0))
    send(.leftMouseUp, m.point(0))
    precondition(board.layoutData == seed)
    board.beginSearch()
    board.search.stringValue = "备忘录"
    board.controlTextDidChange(
      Notification(name: NSControl.textDidChangeNotification, object: board.search))
    precondition(board.results.contains { $0.name == "备忘录" })
    board.escapeKey()
    precondition(!board.searching && !win.isVisible)
    board.onMenu = { launcher.launcherMenu() }
    func context(_ at: CGPoint) -> NSMenu? {
      let event = NSEvent.mouseEvent(with: .rightMouseDown, location: board.convert(at, to: nil),
        modifierFlags: [], timestamp: 1, windowNumber: win.windowNumber, context: nil,
        eventNumber: 1, clickCount: 1, pressure: 1)!
      return board.menu(for: event)
    }
    let blank = CGPoint(x: 8, y: 8)
    precondition(context(blank)?.items.last?.title == Language.quit)
    precondition(context(m.point(0)) == nil)
    board.open(dirs[0])
    precondition(context(blank) == nil)
    let outline = board.folderTitle!.outline.bounds
    send(.leftMouseDown, CGPoint(x: outline.minX + 1, y: outline.minY + 1))
    precondition(board.folder == nil && !board.renaming)
    board.open(dirs[0])
    send(.leftMouseDown, CGPoint(x: outline.minX + 2, y: outline.midY))
    precondition(board.renaming)
    board.editor.stringValue = "不保存"
    board.editor.escape?()
    precondition(!board.renaming && board.layoutData == seed)
    send(.leftMouseDown, CGPoint(x: outline.midX, y: outline.midY))
    board.editor.stringValue = "测试"
    let pad = board.folderTitle!.outline.bounds
    send(.leftMouseDown, CGPoint(x: pad.maxX - 3, y: pad.midY))
    precondition(board.renaming && board.editor.stringValue == "测试")
    called = false
    let icon = m.point(0, folderRows: board.rows)
    send(.leftMouseDown, icon)
    send(.leftMouseUp, icon)
    precondition(!called && board.folder == nil && !board.renaming)
    precondition(board.layoutData.item(dirs[0].id)?.name == "测试")
    board.open(dirs[0])
    send(.leftMouseDown, CGPoint(x: m.panel(board.rows).midX, y: m.panel(board.rows).maxY - 8))
    precondition(board.folder == nil)
    print("PASS home menu, curved title boundary, rename, cancel, close without click-through")
    precondition(!win.isVisible)
    print(
      "PASS offscreen render, app icons, search, keyboard, mouse drag in/out of a folder, rename")
  }
}
