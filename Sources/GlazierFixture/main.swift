import AppKit
import VirtualDisplayAPI

// A stand-in for "some other app's window" that live tests can move, resize and capture
// without touching a window the user cares about.
//
// Usage: GlazierFixture [--front] [--virtual-display]
//   --front            open the window in front of other windows instead of behind them
//   --virtual-display  create a display with no hardware behind it and open the window there
// Prints "ready <pid> <window id> <virtual display id, or 0> <id of the display the window is on>"
// when set up, then runs until killed. With --virtual-display the last two numbers must match, or the
// window is on a real screen. The virtual display goes away when this process exits, however it exits.
// Signal USR1 toggles the window in and out of native full screen, which gives it a Space of its own.

/// Tests that capture the window compare against this colour, so it must not follow the system appearance.
let fixtureColor = NSColor(srgbRed: 0.10, green: 0.60, blue: 0.50, alpha: 1)

final class FilledView: NSView {
    override func draw(_ dirtyRect: NSRect) {
        fixtureColor.setFill()
        bounds.fill()
    }
}

@MainActor
final class Fixture: NSObject, NSApplicationDelegate {
    private let options = Set(CommandLine.arguments.dropFirst())
    private var window: NSWindow?
    /// Releasing this object removes the display, so it is held for the life of the process.
    private var virtualDisplay: CGVirtualDisplay?
    private var fullScreenSignal: DispatchSourceSignal?

    func applicationDidFinishLaunching(_ notification: Notification) {
        listenForFullScreenSignal()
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

    private func listenForFullScreenSignal() {
        // The default action for USR1 ends the process, so it has to be ignored before a dispatch source can see it.
        signal(SIGUSR1, SIG_IGN)
        let source = DispatchSource.makeSignalSource(signal: SIGUSR1, queue: .main)
        source.setEventHandler { MainActor.assumeIsolated { fixture.toggleFullScreen() } }
        source.resume()
        fullScreenSignal = source
    }

    func toggleFullScreen() {
        window?.toggleFullScreen(nil)
    }

    private func makeVirtualDisplay() -> CGVirtualDisplay? {
        let descriptor = CGVirtualDisplayDescriptor()
        descriptor.queue = .main
        descriptor.name = "Glazier Test Display"
        descriptor.maxPixelsWide = 1280
        descriptor.maxPixelsHigh = 800
        descriptor.sizeInMillimeters = CGSize(width: 345, height: 215)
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
        let window = NSWindow(
            contentRect: NSRect(x: 240, y: 240, width: 320, height: 220),
            styleMask: [.titled, .closable, .resizable],
            backing: .buffered,
            defer: false,
            screen: screen
        )
        window.title = "Glazier Fixture"
        window.isReleasedWhenClosed = false
        window.contentView = FilledView()
        window.collectionBehavior = [.fullScreenPrimary]
        self.window = window
        if options.contains("--front") {
            window.orderFrontRegardless()
        } else {
            // Behind every other window, so a test run is not in the user's way.
            window.orderBack(nil)
        }
        if let screen { await moveOntoScreenIfNeeded(window, screen) }
        let pid = ProcessInfo.processInfo.processIdentifier
        print("ready \(pid) \(window.windowNumber) \(virtualDisplay?.displayID ?? 0) \(window.screen?.displayID ?? 0)")
        fflush(stdout)
    }

    /// A window created for the virtual display can come up on the main display instead:
    /// docs/research/virtual-display.md "A window aimed at the new display can land on the main one".
    /// The "note" lines say which way of placing it worked, for that research entry.
    private func moveOntoScreenIfNeeded(_ window: NSWindow, _ screen: NSScreen) async {
        try? await Task.sleep(for: .milliseconds(200))
        guard window.screen?.displayID != screen.displayID else { return print("note placed by the initialiser") }
        window.setFrameOrigin(CGPoint(x: screen.frame.minX + 240, y: screen.frame.minY + 240))
        try? await Task.sleep(for: .milliseconds(200))
        print(window.screen?.displayID == screen.displayID ? "note placed by setFrameOrigin" : "note could not be placed on the screen")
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
