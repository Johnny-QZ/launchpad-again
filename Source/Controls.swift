import AppKit

extension Board {
  func control(_ control: NSControl, textView: NSTextView, doCommandBy s: Selector) -> Bool {
    (control as? Input)?.handle(textView, s) ?? false
  }
  func controlTextDidChange(_ note: Notification) {
    if note.object as? NSTextField === editor {
      needsLayout = true
      needsDisplay = true
      return
    }
    guard note.object as? NSTextField === search else { return }
    applySearch(search.stringValue)
  }
  func applySearch(_ value: String) {
    query = value.folded
    if !searching {
      results = []
      selected = nil
    } else {
      results = layoutData.all.filter { app in
        if textIndex[app.id] == nil { textIndex[app.id] = app.searchText }
        return textIndex[app.id]?.contains(query) == true
      }
      selected = results.isEmpty ? nil : 0
    }
    resultPage = 0
    stopSlide()
    needsDisplay = true
  }
  func beginSearch(_ event: NSEvent? = nil) {
    if folder != nil { closeFolder() }
    endFolderMotion()
    setEditing(false)
    search.isHidden = false
    layoutSubtreeIfNeeded()
    window?.makeFirstResponder(search)
    if let event { search.currentEditor()?.keyDown(with: event) }
    needsDisplay = true
  }
  func clearSearch() {
    search.stringValue = ""
    search.isHidden = true
    applySearch("")
    window?.makeFirstResponder(self)
  }
  func beginName() {
    endFolderMotion()
    guard let folder else { return }
    editor.stringValue = layoutData.item(folder)?.name ?? ""
    renaming = true
    if let title = folderTitle { editor.frame = title.textFrame }
    editor.isHidden = false
    window?.makeFirstResponder(editor)
    editor.selectText(nil)
    needsDisplay = true
  }
  func endName(_ save: Bool) {
    guard renaming else { return }
    if save, let folder {
      layoutData.rename(folder, to: editor.stringValue)
      onSave?(layoutData)
    }
    renaming = false
    editor.isHidden = true
    window?.makeFirstResponder(self)
    needsDisplay = true
  }
  func reset() {
    images.cancelWarmup()
    clearIconPulse()
    endFolderMotion()
    endName(true)
    cancelDrag()
    option = false
    setEditing(false)
    clearSearch()
    folder = nil
    inner = 0
    selected = nil
    page = min(page, layoutData.pages.count - 1)
  }
  func open(_ item: Icon) {
    if item.folder {
      clearSearch()
      animateFolder(item, opening: true)
      folder = item.id
      inner = 0
      selected = nil
      needsDisplay = true
    } else if !editing && !option {
      onLaunch?(item)
    }
  }
  func closeFolder() {
    endName(true)
    stopSlide()
    if let folder, let item = layoutData.item(folder) {
      animateFolder(item, opening: false)
    } else { endFolderMotion() }
    folder = nil
    inner = 0
    selected = nil
    needsDisplay = true
  }
  func escapeKey() {
    if dragging != nil || holding != nil {
      cancelDrag()
    } else if editing {
      setEditing(false)
    } else if renaming {
      endName(false)
    } else if !search.isHidden {
      clearSearch()
    } else if folder != nil {
      closeFolder()
    } else {
      onClose?()
    }
  }
  func launchSelection() {
    let list = visible
    let i = selected ?? 0
    if list.indices.contains(i) { open(list[i]) }
  }
  func navigate(_ code: UInt16) {
    endFolderMotion()
    guard !visible.isEmpty else { return }
    if selected == nil && (code == 123 || code == 124) && deck.count > 1 {
      turn(code == 123 ? -1 : 1)
      return
    }
    let delta = [123: -1, 124: 1, 125: 7, 126: -7][Int(code)] ?? 0
    let n = (selected ?? -delta) + delta
    if n >= visible.count && pageIndex + 1 < deck.count {
      turn(1)
      selected = 0
    } else if n < 0 && pageIndex > 0 {
      turn(-1)
      selected = max(0, visible.count - 1)
    } else {
      selected = max(0, min(n, visible.count - 1))
    }
    needsDisplay = true
  }
  override func keyDown(with event: NSEvent) {
    switch event.keyCode {
    case 53: escapeKey()
    case 36, 76: launchSelection()
    case 123...126: navigate(event.keyCode)
    case 116: turn(-1)
    case 121: turn(1)
    case 51, 117: break
    default:
      if event.modifierFlags.intersection([.command, .control, .function]).isEmpty,
        !(event.charactersIgnoringModifiers ?? "").isEmpty
      {
        beginSearch(event)
      } else {
        super.keyDown(with: event)
      }
    }
  }
  override func flagsChanged(with event: NSEvent) {
    option = event.modifierFlags.contains(.option)
    setEditing(editing)
  }
  func setEditing(_ value: Bool) {
    editing = value
    jiggleTimer?.invalidate()
    jiggleTimer = nil
    if (editing || option) && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion {
      jiggleTimer = Timer.scheduledTimer(withTimeInterval: 1 / 28, repeats: true) { [weak self] _ in
        self?.jiggle += 0.95
        self?.needsDisplay = true
      }
    }
    needsDisplay = true
  }
  func stopSlide() {
    wheelRelease?.invalidate()
    wheelRelease = nil
    wheel = nil
    slideTimer?.invalidate()
    slideTimer = nil
    offset = 0
  }
  private func beyondEdge(_ travel: CGFloat) -> Bool {
    (pageIndex == 0 && travel > 0) || (pageIndex == deck.count - 1 && travel < 0)
  }
  private func dragOffset(_ drag: WheelPager) -> CGFloat {
    let width = bounds.width
    let travel = drag.travel
    let pull = beyondEdge(travel) ? metrics.edgeOffset(travel) : travel * (width / 660)
    // Catch a still-moving page at its visible position when a new gesture begins.
    let carry = drag.initialOffset * max(0, 1 - abs(travel) / 120)
    return max(-width, min(width, pull + carry))
  }

  private func updateDrag() {
    guard let wheel, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
    endFolderMotion()
    if !wheel.stepped {
      offset = dragOffset(wheel)
      needsDisplay = true
      return
    }
    // Blend mechanical wheel notches. Touch events above map directly to the finger.
    guard slideTimer == nil else { return }
    if offset == 0 && !beyondEdge(wheel.travel) {
      // Give the first notch visible feedback even if the next timer tick is late.
      offset = dragOffset(wheel) * 0.18
      needsDisplay = true
    }
    slideTimer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) { [weak self] timer in
      guard let self, let drag = self.wheel else { timer.invalidate(); return }
      let target = self.dragOffset(drag)
      self.offset += (target - self.offset) * 0.45
      if abs(target - self.offset) < 0.25 {
        self.offset = target
        timer.invalidate()
        self.slideTimer = nil
      }
      self.needsDisplay = true
    }
  }

  private func finishDrag(at time: TimeInterval?) {
    guard let wheel else { return }
    let delta = beyondEdge(wheel.travel) ? 0 : wheel.direction(at: time)
    // A second quick swipe may still be catching the previous page.
    // Keep at most two neighboring pages visible throughout the handoff.
    turn(offset * CGFloat(delta) > 0 ? 0 : delta, fromSwipe: true)
  }

  func turn(_ delta: Int, fromSwipe: Bool = false) {
    endFolderMotion()
    let start = offset
    let next = min(deck.count - 1, max(0, pageIndex + delta))
    let change = next - pageIndex
    stopSlide()
    if change != 0 {
      pageIndex = next
      if folder == nil && !searching { warmIcons() }
      selected = nil
    }
    let distance = start + CGFloat(change) * bounds.width
    needsDisplay = true
    if abs(distance) < 1 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return }
    offset = distance
    let follow = fromSwipe && change != 0
    let duration = follow ? 0.32 : 0.24
    let begin = ProcessInfo.processInfo.systemUptime
    slideTimer = Timer.scheduledTimer(withTimeInterval: 1 / 60, repeats: true) {
      [weak self] timer in
      guard let self else {
        timer.invalidate()
        return
      }
      let t = min(1, (ProcessInfo.processInfo.systemUptime - begin) / duration)
      // Continue from exactly the last dragged frame. Retain the old edge release.
      let remaining = follow ? (1 - t) * (1 - t) * (1 + 1.55 * t) : pow(1 - t, 3)
      self.offset = distance * remaining
      self.needsDisplay = true
      if t >= 1 {
        timer.invalidate()
        self.slideTimer = nil
        self.offset = 0
      }
    }
  }
  override func scrollWheel(with e: NSEvent) {
    guard !renaming, dragging == nil, e.momentumPhase.isEmpty else { return }
    let dx = e.scrollingDeltaX == 0 ? e.deltaX : e.scrollingDeltaX
    let dy = e.scrollingDeltaY == 0 ? e.deltaY : e.scrollingDeltaY
    handleScroll(dx: dx, dy: dy, precise: e.hasPreciseScrollingDeltas, phase: e.phase,
                 inverted: e.isDirectionInvertedFromDevice, at: e.timestamp)
  }

  func handleScroll(dx: CGFloat, dy: CGFloat, precise: Bool, phase: NSEvent.Phase,
                    inverted: Bool, at time: Double) {
    if phase.contains(.cancelled) {
      if swiping { turn(0) }
      return
    }
    let began = phase.contains(.began)
    let ended = phase.contains(.ended)
    let moved = dx != 0 || dy != 0
    if began || (wheel == nil && !ended && moved && (phase.isEmpty || phase.contains(.changed))) {
      let start = offset
      stopSlide()
      offset = start
      wheel = WheelPager(hasStart: began, stepped: !precise && phase.isEmpty, initialOffset: start)
    }
    guard swiping else { return }
    if moved {
      wheel?.move(dx: dx, dy: inverted ? -dy : dy, at: time)
      updateDrag()
    }
    if ended {
      finishDrag(at: time)
    } else if wheel?.hasStart == false {
      wheelRelease?.invalidate()
      wheelRelease = Timer.scheduledTimer(withTimeInterval: WheelPager.idleInterval, repeats: false) {
        [weak self] _ in self?.finishDrag(at: nil)
      }
    }
  }
  func hit(_ p: CGPoint, tight: Bool = false) -> Int? {
    let m = metrics
    return visible.indices.first {
      let c = m.point($0, folderRows: rows)
      if tight { return hypot(p.x - c.x, p.y - c.y) < m.dim * 0.29 }
      return abs(p.x - c.x) < m.dim * 0.51 && p.y > c.y - m.dim * 0.5
        && p.y < c.y + m.dim * 0.5 + 14
    }
  }
  func clamp() {
    page = max(0, min(page, layoutData.pages.count - 1))
    if let folder, layoutData.item(folder) == nil { self.folder = nil }
    inner = max(0, min(inner, layoutData.contents(folder).count - 1))
  }
  func cancelDrag() {
    longPress?.invalidate()
    hoverTimer?.invalidate()
    edgeTimer?.invalidate()
    holding = nil
    dragging = nil
    mergeID = nil
    hoverID = nil
    insertion = nil
    edge = 0
    clamp()
    needsDisplay = true
  }
  func mouse(_ event: NSEvent) -> CGPoint { convert(event.locationInWindow, from: nil) }
  override func menu(for event: NSEvent) -> NSMenu? {
    let pt = mouse(event)
    guard folder == nil, dragging == nil, hit(pt) == nil, !metrics.search.contains(pt)
    else { return nil }
    return onMenu?()
  }
  override func mouseDown(with event: NSEvent) {
    stopSlide()
    cancelDrag()
    let pt = mouse(event)
    origin = pt
    lastPoint = pt
    if let title = folderTitle, title.outline.contains(pt) {
      if !renaming { beginName() }
      return
    }
    if renaming {
      closeFolder()
      return
    }
    if folder == nil && metrics.search.contains(pt) {
      if searching && pt.x > metrics.search.maxX - 25 { clearSearch() } else { beginSearch() }
      return
    }
    if deck.count > 1 && abs(pt.y - dotsY) < 12 {
      for i in deck.indices
      where abs(pt.x - bounds.midX - (CGFloat(i) - CGFloat(deck.count - 1) / 2) * 17) < 9 {
        turn(i - pageIndex)
        return
      }
    }
    if (editing || option) && !searching {
      for (i, node) in visible.enumerated()
      where !node.folder && deleteRect(metrics.point(i, folderRows: rows)).contains(pt) {
        let a = NSAlert()
        a.messageText = text("从启动台移除“" + node.name + "”？", "Remove “" + node.name + "” from the grid?")
        a.informativeText = text("应用仍保留在 Mac 上。", "The app will stay on your Mac.")
        a.addButton(withTitle: text("移除", "Remove"))
        a.addButton(withTitle: text("取消", "Cancel"))
        if a.runModal() == .alertFirstButtonReturn {
          layoutData.remove(node.id)
          clamp()
          onSave?(layoutData)
          needsDisplay = true
        }
        return
      }
    }
    guard let idx = hit(pt) else {
      if folder != nil {
        closeFolder()
      } else if editing {
        setEditing(false)
      } else if !search.isHidden {
        clearSearch()
      } else {
        onClose?()
      }
      return
    }
    holding = visible[idx]
    selected = nil
    if !searching && !editing && !option {
      longPress = Timer.scheduledTimer(withTimeInterval: 0.58, repeats: false) { [weak self] _ in
        guard let self, self.holding != nil, self.dragging == nil else { return }
        self.setEditing(true)
      }
    }
    needsDisplay = true
  }
  override func mouseDragged(with event: NSEvent) {
    guard let held = holding, !searching else { return }
    let p = mouse(event)
    lastPoint = p
    guard dragging != nil || hypot(p.x - origin.x, p.y - origin.y) > 5 else { return }
    longPress?.invalidate()
    endFolderMotion()
    dragging = held
    if folder != nil && !metrics.panel(rows).insetBy(dx: -8, dy: -8).contains(p) { closeFolder() }
    let left = folder == nil ? 29 : metrics.panel(rows).minX + 22
    let right = folder == nil ? bounds.width - 29 : metrics.panel(rows).maxX - 22
    let direction = p.x < left ? -1 : p.x > right ? 1 : 0
    if direction != edge {
      edgeTimer?.invalidate()
      edge = direction
      if direction != 0 {
        edgeTimer = Timer.scheduledTimer(withTimeInterval: 0.48, repeats: true) { [weak self] _ in
          guard let self, self.dragging != nil else { return }
          self.turn(direction)
          self.insertion = self.visible.count
          self.hoverTimer?.invalidate()
          self.hoverID = nil
          self.mergeID = nil
        }
      }
    }
    let m = metrics
    let c = m.point(0, folderRows: rows)
    let col = max(0, min(6, Int(((p.x - c.x) / m.stepX).rounded())))
    let row = max(0, min(4, Int(((p.y - c.y) / m.stepY).rounded())))
    let slot = min(visible.count, row * 7 + col)
    insertion = slot
    var hover: String?
    if folder == nil, !held.folder, let i = hit(p, tight: true), visible[i].id != held.id {
      hover = visible[i].id
    }
    if hoverID != hover {
      hoverID = hover
      mergeID = nil
      hoverTimer?.invalidate()
      if let hover {
        if layoutData.item(hover)?.folder == true {
          mergeID = hover
        } else {
          hoverTimer = Timer.scheduledTimer(withTimeInterval: 0.38, repeats: false) {
            [weak self] _ in
            guard let self, self.hoverID == hover else { return }
            self.mergeID = hover
            self.needsDisplay = true
          }
        }
      }
    }
    needsDisplay = true
  }
  override func mouseUp(with event: NSEvent) {
    let chosen = holding
    if let drag = dragging {
      if let mergeID {
        layoutData.merge(drag.id, onto: mergeID)
      } else if let insertion {
        layoutData.move(drag.id, into: folder, page: pageIndex, slot: insertion)
      }
      onSave?(layoutData)
      cancelDrag()
    } else {
      cancelDrag()
      if let chosen, let idx = hit(mouse(event)), visible[idx].id == chosen.id { open(chosen) }
    }
  }
}
