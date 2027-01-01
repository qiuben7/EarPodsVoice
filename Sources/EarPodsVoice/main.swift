import AppKit

let app = NSApplication.shared
let delegate = MenuBarAppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
