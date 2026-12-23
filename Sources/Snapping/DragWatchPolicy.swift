import CoreGraphics

/// A window as the window server lists it.
struct ListedWindow {
    let id: CGWindowID
    let layer: Int
    /// Origin at the top left of the main display.
    let bounds: CGRect
    var owner: String?
}

/// Follows one press of the left mouse button at a time and decides which window it is on, whether that window is
/// being moved or resized, and what of it the main thread hears. It is given what the window server says and asks
/// for nothing itself.
struct DragWatchPolicy {
    /// How many readings may pass with the window where it was before the press counts as something else than a drag
    /// of the window: a selection in it, a slider, a scroll bar.
    static let patience = 30

    private var windowID: CGWindowID = 0
    private var initial: CGRect?
    private var motion = DragMotion.none
    private var looks = 0

    /// The window whose frame the next drag event or mouse up needs, or nil when it needs none. A reading is a round
    /// trip to the window server, so none is made once the window has moved or the patience is spent.
    var windowToRead: CGWindowID? {
        windowID != 0 && motion == .none && looks < Self.patience ? windowID : nil
    }

    /// `windows` is every window on screen, front to back.
    mutating func mouseDown(at point: CGPoint, windows: [ListedWindow]) -> DragSample {
        let hit = windows.first { $0.layer == 0 && $0.bounds.contains(point) }
        (windowID, initial, motion, looks) = (hit?.id ?? 0, hit?.bounds, .none, 0)
        return DragSample(kind: .down, point: point, windowID: windowID, frame: initial)
    }

    /// `frame` is the frame of `windowToRead`, or nil when it was not asked for or not given. The answer is nil when
    /// the event is nothing to the main thread.
    mutating func dragged(to point: CGPoint, frame: CGRect?) -> DragSample? {
        guard windowID != 0 else { return nil }
        look(at: frame)
        guard motion != .none else { return nil }
        // After a resize there is nothing more to say of this press.
        if motion == .resize { windowID = 0 }
        return DragSample(kind: .dragged, point: point, motion: motion)
    }

    /// `frame` as in `dragged`. The button comes up only once, so this is told of whatever the window has done.
    mutating func mouseUp(at point: CGPoint, frame: CGRect?) -> DragSample? {
        guard windowID != 0 else { return nil }
        look(at: frame)
        windowID = 0
        return DragSample(kind: .upped, point: point, motion: motion)
    }

    private mutating func look(at frame: CGRect?) {
        guard windowToRead != nil, let frame else { return }
        looks += 1
        motion = DragMotion(from: initial, to: frame)
    }
}
