import CoreGraphics

/// Whether the pointer lights up the tile under it. A panel that opens under a resting pointer, and a selection
/// just moved by key, must not be answered by a nudge of the mouse: after either, the pointer has to travel
/// `wakeDistance` before a tile lights up again.
struct HoverPolicy: Equatable, Sendable {
    static let wakeDistance: CGFloat = 25

    private var restedAt: CGPoint?
    /// True once the pointer has travelled far enough since the last `rest`.
    private(set) var isAwake = false

    /// The panel has just shown, or a key has moved the selection.
    mutating func rest() {
        self = HoverPolicy()
    }

    /// The pointer is at `point`, in any coordinates that stay the same between calls. Returns whether a tile
    /// may light up.
    mutating func moved(to point: CGPoint) -> Bool {
        guard !isAwake else { return true }
        guard let restedAt else {
            restedAt = point
            return false
        }
        isAwake = hypot(point.x - restedAt.x, point.y - restedAt.y) > Self.wakeDistance
        return isAwake
    }
}
