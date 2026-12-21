import CoreGraphics
import DesktopModel

/// A place on a display's edge where letting go of a dragged window snaps it.
struct SnapArea: Equatable, Sendable {
    let display: DesktopDisplay
    let layout: SnapLayout
}

/// Which snap area the pointer is in. Points and frames have their origin at the top left of the main display.
enum SnapAreaResolver {
    /// How near an edge of the display the pointer has to be.
    static let edgeMargin: CGFloat = 5
    /// How much of each end of a side edge gives the top or the bottom half.
    static let sideEdgeEnd: CGFloat = 150

    /// The area at `point`, on the first display that has one there: where two displays meet, each keeps the
    /// strip along its own edge. A side edge gives that half, and near its top or bottom end the top or bottom
    /// half. The top edge fills the screen. The bottom edge and the corners give nothing of their own: a corner
    /// is the end of its side edge.
    static func area(at point: CGPoint, on displays: [DesktopDisplay]) -> SnapArea? {
        for display in displays {
            if let layout = layout(at: point, in: display.frame) { return SnapArea(display: display, layout: layout) }
        }
        return nil
    }

    /// The edges themselves count as on the display, the far ones too, which `CGRect.contains` leaves out.
    private static func layout(at point: CGPoint, in frame: CGRect) -> SnapLayout? {
        guard point.x >= frame.minX, point.x <= frame.maxX, point.y >= frame.minY, point.y <= frame.maxY else { return nil }
        let isAtLeft = point.x < frame.minX + edgeMargin
        guard isAtLeft || point.x > frame.maxX - edgeMargin else { return point.y < frame.minY + edgeMargin ? .fill : nil }
        if point.y >= frame.maxY - edgeMargin - sideEdgeEnd { return .bottomHalf }
        if point.y <= frame.minY + edgeMargin + sideEdgeEnd { return .topHalf }
        return isAtLeft ? .leftHalf : .rightHalf
    }
}
