import AppKit
import Carbon
import ServiceManagement

final class Panel: NSPanel {
  weak var pagingBoard: Board?
  override func sendEvent(_ event: NSEvent) {
    // The field editor can otherwise swallow scroll events over the search area.
    if event.type == .scrollWheel, let pagingBoard, !ignoresMouseEvents, attachedSheet == nil {
      pagingBoard.scrollWheel(with: event)
      return
    }
    super.sendEvent(event)
  }
  static func overlay(_ rect: CGRect) -> Panel {
    let panel = Panel(contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
                      backing: .buffered, defer: false)
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = false
    panel.isReleasedWhenClosed = false
    panel.isFloatingPanel = true
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue + 1)
    return panel
  }
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func performKeyEquivalent(with e: NSEvent) -> Bool {
    if let tv = firstResponder as? NSTextView,
      e.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command
    {
      switch e.charactersIgnoringModifiers {
      case "a": tv.selectAll(nil)
      case "c": tv.copy(nil)
      case "v": tv.pasteAsPlainText(nil)
      case "x": tv.cut(nil)
      default: return super.performKeyEquivalent(with: e)
      }
      return true
    }
    return super.performKeyEquivalent(with: e)
  }
}

final class Launcher: NSObject, NSApplicationDelegate, NSWindowDelegate {
  var panel: Panel!
  var board: Board!
  var key: Shortcut?
  var showing = false, scanning = false
  let background = DesktopBackdrop()
  var stage: NSView!
  var screenFrame: CGRect?
  var didStart = false
  var alerting = false
  var startedByLogin = false

  var savePending = false
  func applicationWillFinishLaunching(_ notification: Notification) {
    startedByLogin = loginLaunch()
    let main = NSMenu()
    let app = NSMenuItem()
    main.addItem(app)
    let menu = NSMenu()
    menu.addItem(
      withTitle: Language.quit, action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    app.submenu = menu
    NSApp.mainMenu = main
  }
  func loginLaunch() -> Bool {
    let event = NSAppleEventManager.shared().currentAppleEvent
    return event?.paramDescriptor(forKeyword: AEKeyword(keyAEPropData))?.enumCodeValue
      == DescType(keyAELaunchedAsLogInItem)
      || event?.paramDescriptor(forKeyword: AEKeyword(keyAELaunchedAsLogInItem)) != nil
  }
  static func startInBackground(login: Bool, arguments: [String]) -> Bool {
    login || arguments.dropFirst().contains("--standby")
  }
  func applicationDidFinishLaunching(_ notification: Notification) {
    let standby = Self.startInBackground(login: startedByLogin || loginLaunch(),
                                         arguments: CommandLine.arguments)
    if TriggerPolicy.useShortcut {
      key = Shortcut { [weak self] in self?.toggle() }
      if key?.install() == false && !standby {
        report(text("Control + H 已被占用", "Control + H is already in use"), text("在系统设置中取消冲突后，右键点启动台主页空白处重试。", "Resolve the shortcut conflict in System Settings, then right-click empty space in the grid to retry."))
      }
    }
    Pinch.shared.action = { [weak self] frame in self?.pinch(frame) }
    if TriggerPolicy.useShortcut && UserDefaults.standard.bool(forKey: "pinch") {
      _ = Pinch.shared.start()
    }
    didStart = true
    if !standby { show() }
    else if let screen = NSScreen.main { _ = background.image(for: screen) }
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    if didStart && !alerting {
      if !showing { show() } else if !panel.isKeyWindow { panel.makeKeyAndOrderFront(nil) }
    }
    return false
  }
  // This panel can have keyboard focus while the previous app remains active.
  // A focus notification from that app must not cancel the opening gesture.
  func windowDidResignKey(_ notification: Notification) {
    guard showing, !alerting, tracking == nil, settling == nil else { return }
    DispatchQueue.main.async { [weak self] in
      guard let self, self.showing, !self.alerting, self.tracking == nil,
        self.settling == nil, !self.panel.isKeyWindow else { return }
      self.hide(fast: true)
    }
  }
  func applicationDidChangeScreenParameters(_ notification: Notification) {
    // Only close on actual monitor geometry changes, not menu bar / Dock updates.
    if let screenFrame, !NSScreen.screens.contains(where: { $0.frame == screenFrame }) {
      hide(fast: true)
    }
  }
  func applicationWillTerminate(_ notification: Notification) {
    if savePending { try? Library.save(board.layoutData) }
    Pinch.shared.stop()
  }
  func report(_ title: String, _ info: String) {
    alerting = true
    let a = NSAlert()
    a.messageText = title
    a.informativeText = info
    a.runModal()
    alerting = false
  }
  func setup(_ screen: NSScreen) -> Bool {
    let model: Layout
    if FileManager.default.fileExists(atPath: Library.layoutFile.path) {
      do { model = try Library.load() } catch {
        report(text("无法读取布局", "Could not read the layout"), text("为保护你的排序，已保留布局和上一次的副本。", "Your layout and its previous backup have been preserved."))
        return false
      }
    } else {
      if let initial = try? Library.load(Library.initialFile) {
        model = initial
      } else {
        var base = Layout(pages: [[]])
        base.reconcile(Library.installed())
        model = base
      }
    }
    let rect = NSRect(origin: .zero, size: screen.frame.size)
    panel = Panel.overlay(rect)
    panel.delegate = self
    panel.collectionBehavior = [
      .canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle,
    ]
    panel.backgroundColor = .clear
    panel.isOpaque = false
    panel.hasShadow = false
    panel.animationBehavior = .none
    let canvas = NSView(frame: rect)
    canvas.wantsLayer = true
    panel.contentView = canvas
    stage = NSView(frame: rect)
    stage.autoresizingMask = [.width, .height]
    stage.wantsLayer = true
    stage.alphaValue = 0
    canvas.addSubview(stage)
    scrim = Scrim(frame: rect)
    scrim.autoresizingMask = [.width, .height]
    scrim.wantsLayer = true
    stage.addSubview(scrim)
    board = Board(layout: model, frame: rect)
    board.autoresizingMask = [.width, .height]
    stage.addSubview(board)
    panel.pagingBoard = board
    board.onSave = { [weak self] layout in
      do {
        try Library.save(layout)
        self?.savePending = false
      } catch {
        self?.savePending = true
        self?.report(text("布局还没有保存", "Layout not saved"), text("请检查磁盘空间和当前账户的写入权限。", "Check available disk space and write permissions."))
      }
    }
    board.onLaunch = { [weak self] icon in self?.launch(icon) }
    board.onClose = { [weak self] in self?.hide() }
    board.onMenu = { [weak self] in self?.launcherMenu() }
    return true
  }
  func refresh() {
    guard !scanning else { return }
    scanning = true
    DispatchQueue.global(qos: .utility).async { [weak self] in
      let fresh = Library.installed()
      DispatchQueue.main.async {
        guard let self else { return }
        self.scanning = false
        guard self.board.dragging == nil else { return }
        let old = self.board.layoutData
        self.board.layoutData.reconcile(fresh)
        guard old != self.board.layoutData else { return }
        self.board.images.reset()
        if self.showing { self.board.warmIcons() }
        self.board.onSave?(self.board.layoutData)
        if self.board.searching { self.board.applySearch(self.board.search.stringValue) }
        self.board.needsDisplay = true
      }
    }
  }
  var scrim: Scrim!
  var progress: CGFloat = 0
  var settling: Settle?
  var link: CADisplayLink?
  var tracking: Bool?
  var skipTouch = false
  var initialProgress: CGFloat = 0
  var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

  func prepare() -> Bool {
    guard !alerting else { return false }
    if panel?.isVisible == true { return true }
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) })
        ?? NSScreen.main else { return false }
    if panel == nil && !setup(screen) { return false }
    screenFrame = screen.frame
    panel.setFrame(screen.frame, display: false)
    let wallpaper = background.image(for: screen)
    if scrim.wallpaper !== wallpaper { scrim.wallpaper = wallpaper }
    panel.contentView?.layoutSubtreeIfNeeded()
    apply(0)
    panel.contentView?.displayIfNeeded()
    refresh()
    panel.ignoresMouseEvents = true
    if NSApp.isHidden { NSApp.unhideWithoutActivation() }
    // Preview without stealing focus from the previous app if the pinch reverses.
    panel.orderFrontRegardless()
    return true
  }
  func engage() {
    panel.ignoresMouseEvents = false
    if !panel.isVisible { panel.orderFrontRegardless() }
    panel.makeKey()
    if board.search.isHidden && !board.renaming { panel.makeFirstResponder(board) }
  }
  func apply(_ value: CGFloat) {
    let frame = Reveal(value)
    progress = frame.progress
    // Keep the WindowServer surface stable. Composite opacity and scale in one commit.
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    stage.alphaValue = frame.opacity
    if let layer = board.layer { frame.apply(to: layer) }
    CATransaction.commit()
  }
  func stopMotion() {
    link?.invalidate()
    link = nil
    settling = nil
  }
  func settle(open: Bool, speed: CGFloat? = nil, immediate: Bool = false) {
    stopMotion()
    showing = open
    let target: CGFloat = open ? 1 : 0
    if open {
      board.clearIconPulse()
      engage()
    } else {
      panel.ignoresMouseEvents = true
    }
    if immediate || reduceMotion || abs(progress - target) < 0.002 {
      complete(target)
      return
    }
    // The target app is dispatched immediately. Hold the board still for the press.
    let press = !open && board.pulseView != nil ? 0.075 : 0.0
    settling = Settle(from: progress, to: target, at: CACurrentMediaTime() + press, speed: speed)
    // A fully transparent window can be throttled before the first frame.
    guard let screen = panel.screen ?? NSScreen.main else { complete(target); return }
    let tick = screen.displayLink(target: self, selector: #selector(updateFrame(_:)))
    link = tick
    tick.add(to: .main, forMode: .common)
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self, weak tick] in
      guard let self, let tick, self.link === tick else { return }
      self.complete(target)
    }
  }
  @objc func updateFrame(_ sender: CADisplayLink) {
    guard sender === link, let move = settling else { return }
    let time = sender.targetTimestamp
    if time >= move.time + move.duration {
      complete(move.end)
    } else {
      apply(move.value(at: time))
    }
  }
  func complete(_ end: CGFloat) {
    stopMotion()
    apply(end)
    if end == 1 {
      board.warmIcons()
      if !panel.isKeyWindow { panel.makeKey() }
      return
    }
    panel.orderOut(nil)
    screenFrame = nil
    board.reset()
    if NSApp.isActive { NSApp.deactivate() }
  }
  func cancelTracking() {
    if tracking != nil { skipTouch = true }
    tracking = nil
  }
  func pinch(_ frame: PinchFrame) {
    if skipTouch || alerting {
      skipTouch = !frame.ended
      return
    }
    if tracking == nil {
      guard frame.inward != showing else { return }
      if reduceMotion || frame.ended {
        if frame.ended && frame.commits { toggle() }
        return
      }
      guard !frame.inward || prepare() else { return }
      stopMotion()
      initialProgress = progress
      tracking = frame.inward
    }
    guard tracking == frame.inward else { return }
    let distance = (frame.inward ? 1 : 0) - initialProgress
    apply(initialProgress + distance * frame.progress)
    if frame.ended {
      tracking = nil
      settle(open: frame.commits ? frame.inward : !frame.inward, speed: frame.velocity * distance)
    }
  }
  func show() {
    guard !showing, prepare() else { return }
    cancelTracking()
    settle(open: true)
  }
  func hide(fast: Bool = false) {
    guard panel != nil, showing || tracking != nil || (fast && settling != nil) else { return }
    cancelTracking()
    settle(open: false, immediate: fast)
  }
  func toggle() {
    guard !alerting else { return }
    // Recover a hidden or externally ordered-out panel even if its last target was open.
    if showing && (!panel.isVisible || (progress == 0 && settling == nil && tracking == nil)) {
      showing = false
    }
    if tracking == true || showing { hide() } else { show() }
  }
  func launch(_ icon: Icon) {
    guard let url = Library.url(icon) else {
      report(text("找不到“", "Could not find “") + icon.name + "”", text("该应用可能已卸载。长按图标可从启动台移除。", "The app may have been uninstalled. Long-press its icon to remove it from the grid."))
      return
    }
    board.pulseIcon(icon)
    hide()
    NSWorkspace.shared.openApplication(at: url, configuration: .init()) { _, error in
      if let error {
        DispatchQueue.main.async {
          self.report(text("无法打开“", "Could not open “") + icon.name + "”", error.localizedDescription)
        }
      }
    }
  }
  func launcherMenu() -> NSMenu {
    let menu = NSMenu()
    func add(_ title: String, _ selector: Selector, checked: Bool = false) -> NSMenuItem {
      let item = menu.addItem(withTitle: title, action: selector, keyEquivalent: "")
      item.target = self
      item.state = checked ? .on : .off
      return item
    }
    if TriggerPolicy.useShortcut {
      if key?.ref == nil { _ = add(text("重试注册 Control + H", "Retry Control + H"), #selector(retry)) }
      _ = add(text("四指捏合唤起", "Four-Finger Pinch"), #selector(togglePinch), checked: Pinch.shared.on)
      let status = SMAppService.mainApp.status
      _ = add(
        status == .requiresApproval ? text("在系统设置允许登录时启动", "Allow Login Item in System Settings") : text("登录时静默启动", "Start Quietly at Login"), #selector(loginToggle),
        checked: status == .enabled)
    } else {
      let item = NSMenuItem(title: text("⌃H 由系统启动台使用", "Control + H is reserved for the system launcher"), action: nil, keyEquivalent: "")
      menu.addItem(item)
    }
    menu.addItem(.separator())
    let quit = add(Language.quit, #selector(NSApplication.terminate(_:)))
    quit.target = NSApp
    return menu
  }
  @objc func retry() { if key?.install() != true { report(text("Control + H 仍被占用", "Control + H is still in use"), text("请检查系统的键盘快捷键。", "Check your keyboard shortcuts in System Settings.")) } }
  @objc func togglePinch() {
    if Pinch.shared.on {
      if tracking != nil { hide(fast: true) }
      skipTouch = false
      Pinch.shared.stop()
    } else {
      let a = NSAlert()
      a.messageText = text("使用四指捏合打开启动台？", "Enable four-finger pinch?")
      a.informativeText = text("先在系统的触控板设置中关闭同手势的“App”功能，避免同时打开。使用本机触控板接口，仅判断捏合和张开，不保存触控数据。", "Turn off conflicting gestures in Trackpad settings first. This feature uses a private trackpad API to detect pinch and spread gestures. Touch data is not saved.")
      a.addButton(withTitle: text("启用", "Enable"))
      a.addButton(withTitle: text("取消", "Cancel"))
      guard a.runModal() == .alertFirstButtonReturn else { return }
      if !Pinch.shared.start() { report(text("当前系统未提供兼容的触控板接口", "No compatible trackpad interface was found"), text("仍可以使用 ⌃H。", "You can still use Control + H.")) }
    }
    UserDefaults.standard.set(Pinch.shared.on, forKey: "pinch")
  }
  @objc func loginToggle() {
    let service = SMAppService.mainApp
    do {
      if service.status == .enabled {
        try service.unregister()
      } else if service.status == .requiresApproval {
        SMAppService.openSystemSettingsLoginItems()
      } else {
        try service.register()
      }
    } catch { report(text("无法更改登录项", "Could not change the login item"), error.localizedDescription) }
  }
}
