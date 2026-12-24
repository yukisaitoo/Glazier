import CoreGraphics

/// What a change of a window's frame during a drag is.
enum DragMotion: Equatable {
    /// The frame is where it was, or where it was is not known.
    case none
    /// The window is being resized by an edge or a corner: its size changed while at least two of its edges stayed. With
    /// Option held a window grows about its centre, and then no edge stays but the centre does.
    case resize
    case move
    /// The window moved and its size changed with it, as macOS does to a window dragged onto a smaller display.
    case moveWithNewSize

    init(from initial: CGRect?, to current: CGRect) {
        guard let initial, initial != current else {
            self = .none
            return
        }
        guard initial.size != current.size else {
            self = .move
            return
        }
        let sidesKept = [initial.minX == current.minX, initial.maxX == current.maxX].filter { $0 }.count
        let topAndBottomKept = [initial.minY == current.minY, initial.maxY == current.maxY].filter { $0 }.count
        // To within a point: macOS rounds each edge.
        let staysAcross = sidesKept > 0 || abs(initial.midX - current.midX) <= 1
        let staysUpAndDown = topAndBottomKept > 0 || abs(initial.midY - current.midY) <= 1
        self = sidesKept + topAndBottomKept >= 2 || (staysAcross && staysUpAndDown) ? .resize : .moveWithNewSize
    }

    var isMove: Bool { self == .move || self == .moveWithNewSize }
}
