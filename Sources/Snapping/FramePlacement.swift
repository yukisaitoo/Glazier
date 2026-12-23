import CoreGraphics

/// Where a window goes when it takes a size that is not its layout's: against the edge its layout touches, and on its display.
struct FramePlacement {
    let layout: CGRect
    /// The display's visible frame.
    let bounds: CGRect
    /// The edges of `bounds` the layout's frame lies on.
    let edges: SnapEdges

    init(for layout: CGRect, in bounds: CGRect) {
        self.layout = layout
        self.bounds = bounds
        edges = layout.sharedEdges(with: bounds)
    }

    /// The frame for a window that is to sit in the layout at `size`.
    func frame(taking size: CGSize) -> CGRect {
        corrected(CGRect(origin: layout.origin, size: size))
    }

    /// `window`, which may be anywhere, moved to where it belongs in the layout.
    func corrected(_ window: CGRect) -> CGRect {
        OnScreenBounds.constrained(EdgeAlignment.aligned(window, in: layout, touching: edges), to: bounds)
    }
}
