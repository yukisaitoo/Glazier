import CoreGraphics

/// Where a window that did not take its layout's size sits in the layout's frame.
enum EdgeAlignment {
    /// A length within a point of the layout's counts as the layout's. macOS makes a window a point smaller than
    /// asked when the size would put its edge on the edge the Dock holds, and moving such a window would show
    /// the missing point. See docs/research/accessibility.md "A size write that grows a window onto the Dock's
    /// edge comes back a point short".
    static let tolerance: CGFloat = 1

    /// `window` moved, on each axis where its length is not the zone's, against the edge the layout touches, or
    /// to the middle of the zone when the layout touches both edges of that axis or neither. `edges` are the
    /// edges of the display's visible frame the layout lies on. An axis whose length fits is not moved, wherever
    /// the app has put the window along it.
    static func aligned(_ window: CGRect, in zone: CGRect, touching edges: SnapEdges) -> CGRect {
        var result = window
        if abs(window.width - zone.width) > tolerance {
            let (atLeft, atRight) = (edges.contains(.left), edges.contains(.right))
            result.origin.x = position(window.width, in: zone.minX...zone.maxX, atStart: atLeft, atEnd: atRight)
        }
        if abs(window.height - zone.height) > tolerance {
            let (atTop, atBottom) = (edges.contains(.top), edges.contains(.bottom))
            result.origin.y = position(window.height, in: zone.minY...zone.maxY, atStart: atTop, atEnd: atBottom)
        }
        return result
    }

    private static func position(_ length: CGFloat, in zone: ClosedRange<CGFloat>, atStart: Bool, atEnd: Bool) -> CGFloat {
        if atStart, !atEnd { return zone.lowerBound }
        if atEnd, !atStart { return zone.upperBound - length }
        return ((zone.upperBound - zone.lowerBound - length) / 2).rounded() + zone.lowerBound
    }
}
