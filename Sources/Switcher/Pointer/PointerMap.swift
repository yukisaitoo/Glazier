import CoreGraphics
import DesktopModel

/// Where the open panel and its tiles are on screen, as the click tap needs it: a snapshot the main thread
/// publishes, so that a click is placed without asking the main thread anything. Its rectangles are in the
/// coordinates of `CGEvent.location`: points, from the top left of the main display, y growing downward.
struct PointerMap: Equatable, Sendable {
    struct Tile: Equatable, Sendable {
        let windowID: CGWindowID
        /// In the grid's own coordinates, before any scrolling.
        let frame: CGRect
        var buttons: [Button] = []
    }

    /// One window button of a tile.
    struct Button: Equatable, Sendable {
        let command: DesktopWindow.Command
        /// In the grid's own coordinates, as its tile's frame is.
        let frame: CGRect
    }

    /// What a point on screen is on.
    enum Place: Equatable, Sendable {
        case outside
        /// On the panel and on no tile: its padding, the gap between tiles, a row's empty end.
        case panel
        case tile(CGWindowID)
        /// On one of the window buttons of a tile.
        case button(DesktopWindow.Command, CGWindowID)
    }

    /// False while no panel is showing. Every point is then outside.
    var isOpen = false
    var panel = CGRect.zero
    /// The part of the panel the grid shows through. Tiles scrolled out of it cannot be clicked.
    var viewport = CGRect.zero
    /// How far the grid is scrolled: the y in the grid's coordinates that sits at the viewport's top edge.
    var scrollOffset: CGFloat = 0
    var tiles: [Tile] = []

    func place(of point: CGPoint) -> Place {
        guard isOpen, panel.contains(point) else { return .outside }
        guard viewport.contains(point) else { return .panel }
        let inGrid = CGPoint(x: point.x - viewport.minX, y: point.y - viewport.minY + scrollOffset)
        guard let tile = tiles.first(where: { $0.frame.contains(inGrid) }) else { return .panel }
        return tile.buttons.first { $0.frame.contains(inGrid) }.map { .button($0.command, tile.windowID) } ?? .tile(tile.windowID)
    }
}
