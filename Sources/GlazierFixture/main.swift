import AppKit

// A stand-in for "some other app's window" that live tests can move, resize and capture
// without touching a window the user cares about. Usage: GlazierFixture [--front]
// Prints "ready <pid> <window id>" once the window exists, then runs until killed.

/// Tests that capture the window compare against this colour, so it must not follow the system appearance.
let fixtureColor = NSColor(srgbRed: 0.10, green: 0.60, blue: 0.50, alpha: 1)

final class FilledView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        fixtureColor.setFill()
        bounds.fill()
    }
}

let app = NSApplication.shared
// No Dock icon, and the app never becomes active by itself.
app.setActivationPolicy(.accessory)
let window = NSWindow(
    contentRect: NSRect(x: 240, y: 240, width: 320, height: 220),
    styleMask: [.titled, .closable, .resizable],
    backing: .buffered,
    defer: false
)
window.title = "Glazier Fixture"
window.isReleasedWhenClosed = false
window.contentView = FilledView()
if CommandLine.arguments.contains("--front") {
    window.orderFrontRegardless()
} else {
    // Behind every other window, so a test run is not in the user's way.
    window.orderBack(nil)
}
print("ready \(ProcessInfo.processInfo.processIdentifier) \(window.windowNumber)")
fflush(stdout)
app.run()
