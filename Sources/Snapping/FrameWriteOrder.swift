import CoreGraphics

/// Whether a window's size or its position is written first.
enum FrameWriteOrder {
    /// A window that is not wholly on its display is resized first: moving it first can make macOS resize it
    /// against the Dock. Otherwise the order that reaches less far past the display on the way goes first, and
    /// the size when there is nothing in it. See docs/research/accessibility.md "Moving a window that is off
    /// screen before resizing it can make macOS resize it against the Dock".
    static func sizeFirst(from current: CGRect, to target: CGRect, in bounds: CGRect) -> Bool {
        guard bounds.insetBy(dx: -1, dy: -1).contains(current) else { return true }
        let resized = overflow(CGRect(origin: current.origin, size: target.size), past: bounds)
        let moved = overflow(CGRect(origin: target.origin, size: current.size), past: bounds)
        return abs(resized - moved) > 1 ? resized < moved : true
    }

    private static func overflow(_ frame: CGRect, past bounds: CGRect) -> CGFloat {
        max(0, bounds.minX - frame.minX) + max(0, frame.maxX - bounds.maxX)
            + max(0, bounds.minY - frame.minY) + max(0, frame.maxY - bounds.maxY)
    }
}
