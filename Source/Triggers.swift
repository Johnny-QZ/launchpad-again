import AppKit
import Carbon.HIToolbox

enum TriggerPolicy {
  static func replacesSystem(_ major: Int) -> Bool { major >= 26 }
  static let useShortcut = replacesSystem(
    ProcessInfo.processInfo.operatingSystemVersion.majorVersion)
}

final class Shortcut {
  var ref: EventHotKeyRef?
  var handler: EventHandlerRef?
  var action: () -> Void
  private var pressed = false
  init(_ perform: @escaping () -> Void) { action = perform }
  func install() -> Bool {
    guard ref == nil else { return true }
    let dispatcher = GetEventDispatcherTarget()
    var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
      EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
    }
    if handler == nil {
      let status = InstallEventHandler(
        dispatcher,
        { _, event, context in
          guard let context, let event else { return OSStatus(eventNotHandledErr) }
          var hit = EventHotKeyID()
          guard
            GetEventParameter(
              event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
              nil, MemoryLayout<EventHotKeyID>.size, nil, &hit) == noErr,
            hit.signature == 0x594C_414E && hit.id == 1
          else { return OSStatus(eventNotHandledErr) }
          let shortcut = Unmanaged<Shortcut>.fromOpaque(context).takeUnretainedValue()
          let down = GetEventKind(event) == UInt32(kEventHotKeyPressed)
          if down && !shortcut.pressed {
            DispatchQueue.main.async { shortcut.action() }
          }
          shortcut.pressed = down
          return noErr
        }, 2, &events, Unmanaged.passUnretained(self).toOpaque(), &handler)
      guard status == noErr else { return false }
    }
    let id = EventHotKeyID(signature: 0x594C_414E, id: 1)
    return RegisterEventHotKey(UInt32(kVK_ANSI_H), UInt32(controlKey), id, dispatcher, OptionBits(kEventHotKeyExclusive), &ref)
      == noErr
  }
  func uninstall() {
    if let ref { UnregisterEventHotKey(ref); self.ref = nil }
    pressed = false
  }
  deinit {
    uninstall()
    if let handler { RemoveEventHandler(handler) }
  }
}

// Optional trackpad support. Only the radius of 4/5 contact frames goes to the
// recognizer. No coordinates are stored, logged or sent to the application.
struct PinchFrame {
  let inward: Bool
  let progress: CGFloat
  let velocity: CGFloat
  let ended: Bool
  var commits: Bool {
    progress >= 0.88 || (progress >= 0.13 && progress + min(0.32, max(-0.32, velocity * 0.085)) >= 0.47)
  }
}

struct Spread {
  private var radius: Float = 0
  private var start = 0.0
  private var last = 0.0
  private var direction: Bool?
  private var progress: CGFloat = 0
  private var velocity: CGFloat = 0
  private var count = 0
  mutating func feed(_ r: Float, at time: Double, fingers: Int = 4) -> PinchFrame? {
    guard r > 0.025, (4...5).contains(fingers), r.isFinite else {
      defer { self = Spread() }
      guard let inward = direction else { return nil }
      return PinchFrame(inward: inward, progress: progress,
        velocity: time - last > 0.095 ? 0 : velocity, ended: true)
    }
    if radius == 0 || time < last || (direction == nil && time - last > 0.25) {
      self = Spread()
      radius = r
      lastRadius = r
      start = time
      last = time
      count = fingers
      return nil
    }
    // A finger lifting changes the radius even without a pinch.
    if count != fingers {
      radius *= r / lastRadius
      count = fingers
    }
    lastRadius = r
    let displacement = CGFloat(log(radius / r))
    let dt = time - last
    last = time
    if direction == nil {
      guard time - start >= 0.022, abs(displacement) >= 0.075, abs(radius - r) > 0.011 else { return nil }
      direction = displacement > 0
    }
    guard let inward = direction else { return nil }
    let value = min(1, max(0, ((inward ? displacement : -displacement) - 0.065) / 0.48))
    if dt > 0 && dt < 0.10 {
      let rate = min(9, max(-9, (value-progress)/CGFloat(dt)))
      velocity += (rate-velocity) * CGFloat(1-exp(-dt/0.035))
    } else { velocity = 0 }
    progress = value
    return PinchFrame(inward: inward, progress: value, velocity: velocity, ended: false)
  }
  private var lastRadius: Float = 0
}
private typealias MTFrame = @convention(c) (
  UnsafeMutableRawPointer, UnsafeRawPointer?, Int32, Double, Int32
) -> Int32
private typealias MTAttach = @convention(c) (UnsafeMutableRawPointer, MTFrame) -> Void
private typealias MTStart = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void
private typealias MTStop = @convention(c) (UnsafeMutableRawPointer) -> Void
private typealias MTDevices = @convention(c) () -> Unmanaged<CFArray>?
private func receiveTouches(
  _ dev: UnsafeMutableRawPointer, _ ptr: UnsafeRawPointer?, _ n: Int32, _ t: Double, _ seq: Int32
) -> Int32 {
  var radius: Float = 0
  if let ptr, (4...5).contains(n) {
    var sx: Float = 0
    var sy: Float = 0
    var sum: Float = 0
    for i in 0..<Int(n) {
      let x = ptr.load(fromByteOffset: i * 96 + 32, as: Float.self)
      let y = ptr.load(fromByteOffset: i * 96 + 36, as: Float.self)
      guard (0...1).contains(x), (0...1).contains(y) else { return 0 }
      sx += x
      sy += y
      sum += x * x + y * y
    }
    let k = Float(n)
    radius = sqrt(max(0, sum / k - (sx * sx + sy * sy) / (k * k)))
  }
  Pinch.shared.sample(UInt(bitPattern: dev), radius, t, Int(n))
  return 0
}
final class Pinch {
  static let shared = Pinch()
  private var list: CFArray?
  private var handle: UnsafeMutableRawPointer?
  private var devices = [UnsafeMutableRawPointer]()
  private var lock = NSLock()
  private var spreads = [UInt: Spread]()
  private var remove: MTAttach?
  private var stopDevice: MTStop?
  var action: ((PinchFrame) -> Void)?
  var on: Bool { !devices.isEmpty }
  func start() -> Bool {
    if on { return true }
    if handle == nil {
      handle = dlopen(
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW)
    }
    guard let h = handle, let devs = dlsym(h, "MTDeviceCreateList"),
      let reg = dlsym(h, "MTRegisterContactFrameCallback"),
      let unreg = dlsym(h, "MTUnregisterContactFrameCallback"), let run = dlsym(h, "MTDeviceStart"),
      let stop = dlsym(h, "MTDeviceStop"),
      let l = unsafeBitCast(devs, to: MTDevices.self)()?.takeRetainedValue()
    else { return false }
    list = l
    remove = unsafeBitCast(unreg, to: MTAttach.self)
    stopDevice = unsafeBitCast(stop, to: MTStop.self)
    for i in 0..<CFArrayGetCount(l) {
      guard let ref = CFArrayGetValueAtIndex(l, i) else { continue }
      let dev = UnsafeMutableRawPointer(mutating: ref)
      devices.append(dev)
      unsafeBitCast(reg, to: MTAttach.self)(dev, receiveTouches)
      unsafeBitCast(run, to: MTStart.self)(dev, 0)
    }
    return on
  }
  func stop() {
    for dev in devices {
      remove?(dev, receiveTouches)
      stopDevice?(dev)
    }
    devices = []
    list = nil
    lock.lock()
    spreads = [:]
    lock.unlock()
  }
  fileprivate func sample(_ id: UInt, _ r: Float, _ t: Double, _ count: Int) {
    lock.lock()
    let result = spreads[id, default: Spread()].feed(r, at: t, fingers: count)
    lock.unlock()
    if let result { DispatchQueue.main.async { if self.on { self.action?(result) } } }
  }
}
