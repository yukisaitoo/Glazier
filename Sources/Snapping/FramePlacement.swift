import CoreGraphics

/// Where a window goes when it takes a size that is not its layout's: against the edge its layout touches, and on its display.
struct FramePlacement {
    /// The display's visible frame.
    let bounds: CGRect
    /// The edges of `bounds` the layout's frame lies on.
    let edges: SnapEdges

    init(for layout: CGRect, in bounds: CGRect) {
        self.bounds = bounds
        edges = layout.sharedEdges(with: bounds)
    }

    /// The frame for a window that is to sit in `layout` at `size`.
    func frame(in layout: CGRect, taking size: CGSize) -> CGRect {
        corrected(CGRect(origin: layout.origin, size: size), in: layout)
    }

    /// `window`, which may be anywhere, moved to where it belongs in `layout`.
    func corrected(_ window: CGRect, in layout: CGRect) -> CGRect {
        OnScreenBounds.constrained(EdgeAlignment.aligned(window, in: layout, touching: edges), to: bounds)
    }
}
