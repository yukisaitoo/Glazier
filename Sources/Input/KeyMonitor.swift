import AppKit
import Settings

/// Hears the keys that go to this app's own windows. A panel of ours that has the keyboard gets its keys here:
/// macOS delivers them to the app as ordinary key events, and no event tap is involved, so nothing sits in the
/// path of what the user types into other apps.
@MainActor
public final class KeyMonitor {
    /// One key going down.
    public struct KeyPress {
        /// The key's position on the keyboard, whatever the layout prints on it.
        public let keyCode: UInt32
        public let modifiers: Shortcut.Modifiers
        /// macOS sends a key that is held down again and again.
        public let isRepeat: Bool
        /// The window of ours the key was going to.
        public let window: NSWindow?
    }

    private var monitor: Any?

    public init() {}

    /// Calls `handler` on the main thread for each key going down in one of this app's windows, before the window
    /// gets it. A key the handler returns true for goes no further. Replaces an earlier handler.
    public func start(_ handler: @escaping @MainActor (KeyPress) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            // A local monitor runs on the main thread, where AppKit dispatches events.
            let isSwallowed = MainActor.assumeIsolated {
                handler(KeyPress(
                    keyCode: UInt32(event.keyCode), modifiers: Self.modifiers(event.modifierFlags), isRepeat: event.isARepeat,
                    window: event.window))
            }
            return isSwallowed ? nil : event
        }
    }

    public func stop() {
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
    }

    public static func modifiers(_ flags: NSEvent.ModifierFlags) -> Shortcut.Modifiers {
        var modifiers: Shortcut.Modifiers = []
        if flags.contains(.command) { modifiers.insert(.command) }
        if flags.contains(.shift) { modifiers.insert(.shift) }
        if flags.contains(.option) { modifiers.insert(.option) }
        if flags.contains(.control) { modifiers.insert(.control) }
        return modifiers
    }
}
