import AppKit

let app = NSApplication.shared
if HeadlessAsk.runIfRequested() {
    app.setActivationPolicy(.prohibited)  // no Dock icon, no menu bar item, no windows
    app.run()
} else {
    let delegate = AppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    app.run()
}
