import AppKit
import VirtualDisplayAPI

// A stand-in for "some other app's window" that live tests can move, resize and capture
// without touching a window the user cares about.
//
// Usage: GlazierFixture [--front] [--wait] [--virtual-display] [--min-size <w>x<h>] [--fixed-size] [--cell-size <w>x<h>]
//   --front            open the window in front of other windows instead of behind them
//   --wait             keep the window off screen until signal USR2 comes
//   --virtual-display  create a display with no hardware behind it and open the window there
//   --min-size         give the window a smallest size, as many apps' windows have
//   --fixed-size       make the window one that cannot be resized
//   --cell-size        let the window only take sizes that are whole multiples of this, as a terminal's does
// Prints "ready <pid> <window id> <virtual display id, or 0> <id of the display the window is on>"
// when set up, then runs until killed. With --virtual-display the last two numbers must match, or the
// window is on a real screen. The virtual display goes away when this process exits, however it exits.
// Signal USR1 toggles the window in and out of native full screen, which gives it a Space of its own.
// On a terminate or interrupt signal it leaves full screen first, then exits. A kill signal cannot be
// caught, so never send one while the window is in full screen on a virtual display:
// docs/research/testing-facts.md "A full screen window on a virtual display takes the focus, and killing it strands its Space".

/// Tests that capture the window compare against this colour, so it must not follow the system appearance.
let fixtureColor = NSColor(srgbRed: 0.10, green: 0.60, blue: 0.50, alpha: 1)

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

final class FilledView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        fixtureColor.setFill()
        bounds.fill()
    }
}

@MainActor
final class Fixture: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let options = Set(CommandLine.arguments.dropFirst())
    private var window: NSWindow?
    /// Releasing this object removes the display, so it is held for the life of the process.
    private var virtualDisplay: CGVirtualDisplay?
    private var signals: [DispatchSourceSignal] = []
    private var isChangingFullScreen = false
    private var isStopping = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        listen(for: SIGUSR1) { fixture.toggleFullScreen() }
        listen(for: SIGUSR2) { fixture.putOnScreen() }
        listen(for: SIGTERM) { fixture.leaveFullScreenThenExit() }
        listen(for: SIGINT) { fixture.leaveFullScreenThenExit() }
        guard options.contains("--virtual-display") else {
            Task { await showWindow(on: nil) }
            return
        }
        guard let display = makeVirtualDisplay() else { fail("could not create the virtual display") }
        virtualDisplay = display
        Task {
            // AppKit learns about a new display on a later run-loop turn.
            for _ in 0..<50 where screen(for: display) == nil {
                try? await Task.sleep(for: .milliseconds(100))
            }
            guard let screen = screen(for: display) else { fail("the virtual display never appeared as a screen") }
            await showWindow(on: screen)
        }
    }

    private func screen(for display: CGVirtualDisplay) -> NSScreen? {
        NSScreen.screens.first { $0.displayID == display.displayID }
    }

    private func listen(for signalNumber: Int32, _ handler: @escaping @MainActor () -> Void) {
        // A dispatch source only sees a signal whose default action has been switched off.
        signal(signalNumber, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: signalNumber, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated(handler) }
        source.resume()
        signals.append(source)
    }

    func toggleFullScreen() {
        guard let window, !isChangingFullScreen, !isStopping else { return }
        isChangingFullScreen = true
        window.toggleFullScreen(nil)
    }

    /// A transition that is running is waited for. Killed in full screen, the window can leave its Space behind.
    /// See docs/research/testing-facts.md "A full screen window on a virtual display takes the focus, and killing it strands its Space".
    func leaveFullScreenThenExit() {
        guard !isStopping else { return }
        isStopping = true
        // If the transition never reports back, exiting anyway beats a fixture that cannot be stopped. The scripts wait
        // for longer than this.
        DispatchQueue.main.asyncAfter(deadline: .now() + 6) { exit(0) }
        if !isChangingFullScreen { leaveOrExit() }
    }

    private func leaveOrExit() {
        guard let window, window.styleMask.contains(.fullScreen) else { exit(0) }
        isChangingFullScreen = true
        window.toggleFullScreen(nil)
    }

    private func transitionEnded() {
        isChangingFullScreen = false
        guard isStopping else { return }
        // Not from inside AppKit's own call.
        DispatchQueue.main.async { MainActor.assumeIsolated { self.leaveOrExit() } }
    }

    func windowDidEnterFullScreen(_ notification: Notification) { transitionEnded() }
    func windowDidExitFullScreen(_ notification: Notification) { transitionEnded() }
    func windowDidFailToEnterFullScreen(_ window: NSWindow) { transitionEnded() }
    func windowDidFailToExitFullScreen(_ window: NSWindow) { isChangingFullScreen = false }

    private func makeVirtualDisplay() -> CGVirtualDisplay? {
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.queue = .main
        descriptor.name = "Glazier Test Display"
        descriptor.maxPixelsWide = 1280
        descriptor.maxPixelsHigh = 800
        descriptor.sizeInMillimeters = CGSize(width: 345, height: 215)
        // The same numbers every run, so macOS treats it as the same display each time.
        descriptor.vendorID = 0x474C
        descriptor.productID = 0x5A52
        descriptor.serialNum = 1
        guard let display = CGVirtualDisplay(descriptor: descriptor) else { return nil }
        let settings = CGVirtualDisplaySettings()
        settings.hiDPI = 0
        settings.modes = [CGVirtualDisplayMode(width: 1280, height: 800, refreshRate: 60)]
        return display.apply(settings) ? display : nil
    }

    private func showWindow(on screen: NSScreen?) async {
        // With a screen, the rect is relative to that screen's origin. Without one, it is in global coordinates.
        let window = SteppedWindow(
            contentRect: NSRect(x: 240, y: 240, width: 320, height: 220),
            styleMask: options.contains("--fixed-size") ? [.titled, .closable] : [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        if let minimum = size(after: "--min-size") { window.minSize = minimum }
        if let cell = size(after: "--cell-size") { window.cell = cell }
        window.title = "Glazier Fixture"
        window.isReleasedWhenClosed = false
        window.contentView = FilledView()
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        self.window = window
        if !options.contains("--wait") { putOnScreen() }
        if let screen { await moveOntoScreenIfNeeded(window, screen) }
        let pid = ProcessInfo.processInfo.processIdentifier
        print("ready \(pid) \(window.windowNumber) \(virtualDisplay?.displayID ?? 0) \(window.screen?.displayID ?? 0)")
        fflush(stdout)
    }

    func putOnScreen() {
        guard let window, !window.isVisible else { return }
        // Behind every other window, so a test run is not in the user's way.
        if options.contains("--front") { window.orderFrontRegardless() } else { window.orderBack(nil) }
    }

    /// The fallback for a window that is not on `screen` although the initialiser was given it. One created with global
    /// coordinates alone comes up on the main display:
    /// docs/research/testing-facts.md "A window must be created for the screen, not just at coordinates on it".
    /// The "note" lines say which way of placing it worked, for that research entry.
    private func moveOntoScreenIfNeeded(_ window: NSWindow, _ screen: NSScreen) async {
        try? await Task.sleep(for: .milliseconds(200))
        guard window.screen?.displayID != screen.displayID else { return print("note placed by the initialiser") }
        window.setFrameOrigin(CGPoint(x: screen.frame.minX + 240, y: screen.frame.minY + 240))
        try? await Task.sleep(for: .milliseconds(200))
        print(window.screen?.displayID == screen.displayID ? "note placed by setFrameOrigin" : "note could not be placed on the screen")
    }

    /// The size written as `<w>x<h>` after a flag, or nil.
    private func size(after flag: String) -> CGSize? {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: flag), index + 1 < arguments.count else { return nil }
        let parts = arguments[index + 1].split(separator: "x").compactMap { Double(String($0)) }
        return parts.count == 2 ? CGSize(width: parts[0], height: parts[1]) : nil
    }

    private func fail(_ message: String) -> Never {
        print("failed \(message)")
        fflush(stdout)
        exit(1)
    }
}

extension NSScreen {
    var displayID: CGDirectDisplayID? {
        (deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }
}

let app = NSApplication.shared
let fixture = Fixture()
app.delegate = fixture
// No Dock icon, and the app never becomes active by itself.
app.setActivationPolicy(.accessory)
app.run()
