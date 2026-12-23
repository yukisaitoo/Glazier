import CoreGraphics
import DesktopModel
import Foundation
import Synchronization

/// One thing the pointer did that a drag to snap has to know of.
struct DragSample: Sendable {
    enum Kind: Sendable {
        case down
        case dragged
        case upped
    }

    let kind: Kind
    /// Origin at the top left of the main display.
    let point: CGPoint
    /// At mouse down: the frontmost ordinary window at the pointer, and where it is. 0 and nil when there is none.
    var windowID: CGWindowID = 0
    var frame: CGRect?
    var missionControlIsUp = false
    /// What the window has done since the button went down.
    var motion = DragMotion.none
}

/// Reads the window server for `DragWatchPolicy`, on the tap thread and without asking any app: at mouse down one
/// listing of the windows on screen, then the one window's frame for as long as the policy asks for it. A mouse
/// event at the plain session tap does not name its window.
/// See docs/research/input.md "A mouse event names its window only at the annotated session tap".
///
/// Only the tap thread touches it: that is what makes the unchecked `Sendable` true.
final class DragTracker: @unchecked Sendable {
    private var policy = DragWatchPolicy()

    /// What to tell the main thread of this event, or nil when it is nothing to it.
    func sample(_ type: CGEventType, _ event: CGEvent) -> DragSample? {
        switch type {
        case .leftMouseDown:
            let windows = Self.windowsOnScreen()
            var sample = policy.mouseDown(at: event.location, windows: windows)
            let surfaces = windows.map { MissionControlOverlay.Surface(ownerName: $0.owner, layer: $0.layer, bounds: $0.bounds) }
            sample.missionControlIsUp = MissionControl.gesture(in: surfaces) != .none
            return sample
        case .leftMouseDragged:
            return policy.dragged(to: event.location, frame: policy.windowToRead.flatMap(Self.frame))
        case .leftMouseUp:
            return policy.mouseUp(at: event.location, frame: policy.windowToRead.flatMap(Self.frame))
        default:
            return nil
        }
    }

    /// Every window on screen, front to back. One round trip to the window server.
    private static func windowsOnScreen() -> [ListedWindow] {
        let listed = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
        return listed.compactMap { window in
            guard let id = window[kCGWindowNumber as String] as? CGWindowID, let layer = window[kCGWindowLayer as String] as? Int,
                let bounds = (window[kCGWindowBounds as String] as? NSDictionary).flatMap({ CGRect(dictionaryRepresentation: $0) })
            else { return nil }
            return ListedWindow(id: id, layer: layer, bounds: bounds, owner: window[kCGWindowOwnerName as String] as? String)
        }
    }

    private static func frame(of windowID: CGWindowID) -> CGRect? {
        let listed = CGWindowListCopyWindowInfo([.optionIncludingWindow], windowID) as? [[String: Any]] ?? []
        return (listed.first?[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0) }
    }
}

/// Carries samples from the tap thread to the main thread. Drag events come about 45 times a second, and only
/// the newest one matters, so a drag sample that is still waiting is replaced by the next.
final class DragInbox: Sendable {
    private struct Waiting {
        var samples: [DragSample] = []
        var isDrainAsked = false
    }

    private let waiting = Mutex(Waiting())

    /// True when nobody has yet been asked to drain: the caller then has to ask.
    func add(_ sample: DragSample) -> Bool {
        waiting.withLock { waiting in
            if sample.kind == .dragged, waiting.samples.last?.kind == .dragged { waiting.samples.removeLast() }
            waiting.samples.append(sample)
            defer { waiting.isDrainAsked = true }
            return !waiting.isDrainAsked
        }
    }

    func drain() -> [DragSample] {
        waiting.withLock { waiting in
            defer { waiting = Waiting() }
            return waiting.samples
        }
    }
}
