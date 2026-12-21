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

/// Follows a press of the left mouse button on the tap thread and says, without asking any app, whether the
/// window under it is being moved or resized. It reads the window server and nothing else: at mouse down one
/// listing of the windows on screen, then the one window's frame per drag event until it is known what the
/// window is doing. A mouse event at the plain session tap does not name its window.
/// See docs/research/input.md "A mouse event names its window only at the annotated session tap".
///
/// Only the tap thread touches it: that is what makes the unchecked `Sendable` true.
final class DragTracker: @unchecked Sendable {
    /// How many drag events may pass with the window where it was before the press counts as something else
    /// than a drag of the window: a selection in it, a slider, a scroll bar.
    static let patience = 30

    private var windowID: CGWindowID = 0
    private var initial: CGRect?
    private var motion = DragMotion.none
    private var looks = 0

    /// What to tell the main thread of this event, or nil when it is nothing to it.
    func sample(_ type: CGEventType, _ event: CGEvent) -> DragSample? {
        let point = event.location
        switch type {
        case .leftMouseDown:
            let windows = Self.windowsOnScreen()
            let hit = windows.first { $0.layer == 0 && $0.bounds.contains(point) }
            (windowID, initial, motion, looks) = (hit?.id ?? 0, hit?.bounds, .none, 0)
            let surfaces = windows.map { MissionControlOverlay.Surface(ownerName: $0.owner, layer: $0.layer, bounds: $0.bounds) }
            let isUp = MissionControl.gesture(in: surfaces) != .none
            return DragSample(kind: .down, point: point, windowID: windowID, frame: initial, missionControlIsUp: isUp)
        case .leftMouseDragged:
            guard windowID != 0 else { return nil }
            look()
            guard motion != .none else { return nil }
            // After a resize there is nothing more to say of this press.
            if motion == .resize { windowID = 0 }
            return DragSample(kind: .dragged, point: point, motion: motion)
        case .leftMouseUp:
            guard windowID != 0 else { return nil }
            look()
            windowID = 0
            return DragSample(kind: .upped, point: point, motion: motion)
        default:
            return nil
        }
    }

    /// Reads the window's frame once more, until it has moved or the patience is spent.
    private func look() {
        guard motion == .none, looks < Self.patience, let now = Self.frame(of: windowID) else { return }
        looks += 1
        motion = DragMotion(from: initial, to: now)
    }

    private struct ListedWindow {
        let id: CGWindowID
        let layer: Int
        let bounds: CGRect
        let owner: String?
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
