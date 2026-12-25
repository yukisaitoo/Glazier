import AppKit

// A stand-in for "some other app's window" that live tests can move and resize without touching a window the user
// cares about. It opens behind the others.
//
// Usage: GlazierFixture [--wait] [--min-size <w>x<h>] [--fixed-size] [--cell-size <w>x<h>]
//   --wait             keep the window off screen until signal USR2 comes
//   --min-size         give the window a smallest size, as many apps' windows have
//   --fixed-size       make the window one that cannot be resized
//   --cell-size        let the window only take sizes that are whole multiples of this, as a terminal's does
// Prints "ready <pid> <window id>" when set up, then runs until killed.

/// A window that only takes sizes that are whole multiples of a cell, keeping its top left corner.
final class SteppedWindow: NSWindow {
    var cell = CGSize(width: 1, height: 1)

    override func setFrame(_ frameRect: NSRect, display flag: Bool) {
        let size = CGSize(
            width: (frameRect.width / cell.width).rounded(.down) * cell.width,
            height: (frameRect.height / cell.height).rounded(.down) * cell.height)
        // AppKit measures from the bottom, so the origin moves up by what the height lost.
        let origin = CGPoint(x: frameRect.minX, y: frameRect.minY + frameRect.height - size.height)
        super.setFrame(NSRect(origin: origin, size: size), display: flag)
    }
}

@MainActor
final class Fixture: NSObject, NSApplicationDelegate {
    private let options = Set(CommandLine.arguments.dropFirst())
    private var window: NSWindow?
    private var showSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // A dispatch source only sees a signal whose default action has been switched off.
        signal(SIGUSR2, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR2, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { fixture.window?.orderBack(nil) } }
        source.resume()
        showSignal = source
        makeWindow()
    }

    private func makeWindow() {
        let window = SteppedWindow(
            contentRect: NSRect(x: 240, y: 240, width: 320, height: 220),
            styleMask: options.contains("--fixed-size") ? [.titled, .closable] : [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false
        )
        if let minimum = size(after: "--min-size") { window.minSize = minimum }
        if let cell = size(after: "--cell-size") { window.cell = cell }
        window.title = "Glazier Fixture"
        window.isReleasedWhenClosed = false
        self.window = window
        if !options.contains("--wait") { window.orderBack(nil) }
        print("ready \(ProcessInfo.processInfo.processIdentifier) \(window.windowNumber)")
        fflush(stdout)
    }

    /// The size written as `<w>x<h>` after a flag, or nil.
    private func size(after flag: String) -> CGSize? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let parts = arguments[index + 1].split(separator: "x").compactMap { Double(String($0)) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }
}

let app = NSApplication.shared
let fixture = Fixture()
app.delegate = fixture
// No Dock icon, and the app never becomes active by itself.
app.setActivationPolicy(.accessory)
app.run()
