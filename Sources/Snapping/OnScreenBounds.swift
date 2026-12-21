import CoreGraphics

/// Keeps a window that could not be made small enough for its layout on its display.
enum OnScreenBounds {
    /// `frame` moved so that it does not reach past `bounds`. A frame larger than the bounds keeps its left and
    /// top edges inside, where the title bar is.
    static func constrained(_ frame: CGRect, to bounds: CGRect) -> CGRect {
        guard !frame.isNull, !frame.isInfinite, !bounds.isNull, !bounds.isInfinite else { return frame }
        var result = frame
        result.origin.x = max(min(frame.minX, bounds.maxX - frame.width), bounds.minX)
        result.origin.y = max(min(frame.minY, bounds.maxY - frame.height), bounds.minY)
        return result
    }
}
