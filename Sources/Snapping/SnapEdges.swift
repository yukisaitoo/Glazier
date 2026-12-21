import CoreGraphics

/// Edges of a rect whose origin is at its top left: the top is the smaller y.
struct SnapEdges: OptionSet, Sendable {
    let rawValue: Int

    static let left = SnapEdges(rawValue: 1 << 0)
    static let right = SnapEdges(rawValue: 1 << 1)
    static let top = SnapEdges(rawValue: 1 << 2)
    static let bottom = SnapEdges(rawValue: 1 << 3)
}

extension CGRect {
    /// The edges that lie on the same edge of `other`.
    func sharedEdges(with other: CGRect) -> SnapEdges {
        var edges: SnapEdges = []
        if minX == other.minX { edges.insert(.left) }
        if maxX == other.maxX { edges.insert(.right) }
        if minY == other.minY { edges.insert(.top) }
        if maxY == other.maxY { edges.insert(.bottom) }
        return edges
    }
}
