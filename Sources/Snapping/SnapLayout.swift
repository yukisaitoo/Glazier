/// A place a snapped window goes, as the part of the display's visible frame it takes on each axis. A new layout
/// is a new value here and nothing else: a quarter would be leading on both axes.
public struct SnapLayout: Hashable, Sendable {
    public enum Span: Sendable {
        /// From edge to edge.
        case full
        /// Against the left edge, or the top.
        case leading
        /// Against the right edge, or the bottom.
        case trailing
    }

    public let horizontal: Span
    public let vertical: Span

    public static let leftHalf = SnapLayout(horizontal: .leading, vertical: .full)
    public static let rightHalf = SnapLayout(horizontal: .trailing, vertical: .full)
    public static let topHalf = SnapLayout(horizontal: .full, vertical: .leading)
    public static let bottomHalf = SnapLayout(horizontal: .full, vertical: .trailing)
    public static let fill = SnapLayout(horizontal: .full, vertical: .full)

    /// Whether the layout sits against an edge, and so has a size that a repeated shortcut can cycle.
    var canCycleSize: Bool { horizontal != .full || vertical != .full }
}

/// How much of the visible frame a layout that sits against an edge takes, along the axis it does not fill.
public struct SnapFraction: Hashable, Sendable {
    let numerator: Int
    let denominator: Int

    static let half = SnapFraction(numerator: 1, denominator: 2)
    static let twoThirds = SnapFraction(numerator: 2, denominator: 3)
    static let oneThird = SnapFraction(numerator: 1, denominator: 3)
}
