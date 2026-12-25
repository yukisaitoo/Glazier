/// What pressing a layout's shortcut again does.
enum SnapRepeatPolicy {
    /// The sizes a repeated shortcut goes through, starting again after the last.
    static let cycle: [SnapFraction] = [.half, .twoThirds, .oneThird]

    /// The size for a press of `layout`. `last` is the window's last snap, and only if the window still sits
    /// where that snap left it: `SnapHistory.last` answers that.
    static func fraction(for layout: SnapLayout, after last: SnapHistory.Entry?, cyclesSizes: Bool) -> SnapFraction {
        guard cyclesSizes, layout.canCycleSize, let last, last.layout == layout else { return cycle[0] }
        return cycle[last.count % cycle.count]
    }
}
