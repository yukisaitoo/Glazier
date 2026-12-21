import CoreGraphics

/// What a change of a window's frame during a drag is.
enum DragMotion: Equatable {
    /// The frame is where it was, or where it was is not known.
    case none
    /// The window is being resized by an edge or a corner: its size changed while at least two of its edges stayed.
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
        self = sidesKept + topAndBottomKept >= 2 ? .resize : .moveWithNewSize
    }

    var isMove: Bool { self == .move || self == .moveWithNewSize }
}
