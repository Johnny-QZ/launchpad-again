import AppKit

let application = NSApplication.shared
let delegate = Launcher()
application.setActivationPolicy(.accessory)
application.delegate = delegate
application.run()
