import CoreGraphics
import DesktopModel

/// Works out where a layout puts a window. Rects have their origin at the top left of the main display.
enum SnapFrameResolver {
    /// The display a window counts as being on: the first that holds all of it, or else the one that holds most
    /// of it, or else the main display, which is the first.
    static func display(of window: CGRect, among displays: [DesktopDisplay]) -> DesktopDisplay? {
        if let holder = displays.first(where: { $0.frame.contains(window) }) { return holder }
        let shares = displays.map { display in
            let shared = display.frame.intersection(window)
            return shared.isNull ? 0 : shared.width * shared.height
        }
        guard let most = shares.max(), most > 0, let index = shares.firstIndex(of: most) else { return displays.first }
        return displays[index]
    }

    /// Where a press of `layout` puts a window that is now at `window`: on the display the window is on, at the
    /// size the repeat cycle has reached. `last` is the window's last snap if it has not moved since. Nil with no display.
    static func target(
        of layout: SnapLayout, for window: CGRect, after last: SnapHistory.Entry?, on displays: [DesktopDisplay], cyclesSizes: Bool
    ) -> CGRect? {
        guard let display = display(of: window, among: displays) else { return nil }
        let fraction = SnapRepeatPolicy.fraction(for: layout, after: last, cyclesSizes: cyclesSizes)
        return frame(of: layout, taking: fraction, in: display.visibleFrame)
    }

    /// The frame of `layout` in a display's visible frame. A size that is not a whole number of points is
    /// rounded down, and the window keeps to its edge, so two halves of an odd width leave one point between them.
    static func frame(of layout: SnapLayout, taking fraction: SnapFraction, in visible: CGRect) -> CGRect {
        let (x, width) = extent(layout.horizontal, fraction, from: visible.minX, length: visible.width)
        let (y, height) = extent(layout.vertical, fraction, from: visible.minY, length: visible.height)
        return CGRect(x: x, y: y, width: width, height: height)
    }

    private static func extent(
        _ span: SnapLayout.Span, _ fraction: SnapFraction, from start: CGFloat, length: CGFloat
    ) -> (start: CGFloat, length: CGFloat) {
        guard span != .full else { return (start, length) }
        let taken = (length * CGFloat(fraction.numerator) / CGFloat(fraction.denominator)).rounded(.down)
        return (span == .leading ? start : start + length - taken, taken)
    }
}
