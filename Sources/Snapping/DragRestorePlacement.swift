import CoreGraphics

/// Where a snapped window goes when a drag gives it back the size it had before the snap.
enum DragRestorePlacement {
    /// How far inside the window's right edge the pointer is kept, at least.
    static let inset: CGFloat = 32

    /// Where the pointer holds the window now, worked out from where it took hold: the window is at `current`,
    /// was at `initial` when the button went down, and the pointer was then at `mouseDown`. `fallback` is the
    /// pointer's place now, for when the start of the drag is not known. A late pointer sample would put the
    /// hold somewhere else than where the user sees it.
    static func grabPoint(in current: CGRect, initial: CGRect?, mouseDown: CGPoint?, fallback: CGPoint) -> CGPoint {
        guard let initial, let mouseDown else { return fallback }
        return CGPoint(x: current.minX + mouseDown.x - initial.minX, y: current.minY + mouseDown.y - initial.minY)
    }

    /// The frame for a window now at `current` that is given `size`. It keeps its top left corner, and goes right
    /// only as far as it takes to keep the pointer on it, never past where its right edge was.
    static func frame(from current: CGRect, size: CGSize, pointer: CGPoint?) -> CGRect {
        var restored = CGRect(origin: current.origin, size: size)
        guard let pointer else { return restored }
        let shift = pointer.x - current.minX - (size.width - min(inset, size.width / 2))
        restored.origin.x += min(max(0, shift), max(0, current.width - size.width))
        return restored
    }
}
