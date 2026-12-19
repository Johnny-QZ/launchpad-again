import AppKit

// A single drag owns the page until lift. Only devices without a begin event
// use the idle timer, so a stationary finger can hold the page indefinitely.
struct WheelPager {
  static let idleInterval: TimeInterval = 0.16
  let hasStart: Bool
  let stepped: Bool
  let initialOffset: CGFloat
  private var x: CGFloat = 0
  private var y: CGFloat = 0
  private var vertical: Bool?
  private var lastMove: TimeInterval?
  private var velocity: CGFloat = 0
  private(set) var travel: CGFloat = 0

  init(hasStart: Bool, stepped: Bool, initialOffset: CGFloat) {
    self.hasStart = hasStart
    self.stepped = stepped
    self.initialOffset = initialOffset
  }

  mutating func move(dx: CGFloat, dy: CGFloat, at time: TimeInterval) {
    let scale: CGFloat = stepped ? 70 : 1
    x += dx * scale
    y += dy * scale
    let useY = vertical ?? (abs(y) > abs(x))
    if max(abs(x), abs(y)) >= 6 { vertical = useY }
    let next = useY ? y : x
    let delta = next - travel
    guard delta != 0 else { return }
    let dt = time - (lastMove ?? (time - 1.0 / 60))
    if dt > 0.1 || dt <= 0 {
      velocity = 0
    } else {
      let speed = delta / max(dt, 1.0 / 240)
      velocity = velocity.sign == speed.sign ? 0.35 * velocity + 0.65 * speed : speed
    }
    lastMove = time
    travel = next
  }

  func direction(at release: TimeInterval?) -> Int {
    guard travel != 0 else { return 0 }
    let sign = travel < 0 ? 1 : -1
    if stepped { return sign }
    // Project a short flick, but never use stale speed after a pause.
    let age = (release ?? .infinity) - (lastMove ?? 0)
    let speed = age >= 0 && age < 0.1 ? velocity : 0
    let threshold: CGFloat = hasStart ? 55 : 12
    if abs(travel) < min(14, threshold) { return 0 }
    let projection = travel + min(52, max(-52, speed * 0.075))
    return projection.sign == travel.sign && abs(projection) >= threshold ? sign : 0
  }
}
