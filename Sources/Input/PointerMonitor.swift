import AppKit

/// Tells of the pointer moving and of a mouse button going down, wherever on screen, while it is started. No
/// event tap is involved: AppKit hands this app a copy of what goes to other apps, and nothing can be held back.
/// For something that is on screen for a moment, like a panel beside the Dock, which starts it when it shows
/// and stops it when it goes.
@MainActor
public final class PointerMonitor {
    public enum Happening: Sendable {
        case moved
        /// A button went down in another app. A press in one of this app's own windows is not reported.
        case pressedElsewhere
    }

    private var monitors: [Any] = []

    public init() {}

    public var isStarted: Bool { !monitors.isEmpty }

    /// Calls `handler` on the main thread for each happening, until `stop`. Replaces an earlier handler.
    public func start(_ handler: @escaping @MainActor (Happening) -> Void) {
        stop()
        let presses: NSEvent.EventTypeMask = [.leftMouseDown, .rightMouseDown, .otherMouseDown]
        // Both monitors run on the main thread, where AppKit dispatches events.
        let global = NSEvent.addGlobalMonitorForEvents(matching: presses.union(.mouseMoved)) { event in
            let happening: Happening = event.type == .mouseMoved ? .moved : .pressedElsewhere
            MainActor.assumeIsolated { handler(happening) }
        }
        // A global monitor is not told of what goes to this app's own windows.
        let local = NSEvent.addLocalMonitorForEvents(matching: .mouseMoved) { event in
            MainActor.assumeIsolated { handler(.moved) }
            return event
        }
        monitors = [global, local].compactMap { $0 }
    }

    public func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }
}
