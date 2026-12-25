import CoreGraphics
import DesktopModel

/// Where an open panel and its tiles are, for placing the pointer on them. `panel`, `viewport` and the point given to
/// `place(of:)` share one coordinate space, in points with y growing downward, which whoever makes the map chooses.
/// The switcher publishes one in screen coordinates for the click tap (`ClickTapState`), and a Dock preview keeps one in
/// the coordinates of its content view.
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

    /// What a point is on.
    enum Place: Equatable, Sendable {
        case outside
        /// On the panel and on no tile: its padding, the gap between tiles, a row's empty end.
        case panel
        case tile(CGWindowID)
        /// On one of the window buttons of a tile.
        case button(DesktopWindow.Command, CGWindowID)

        /// The window of the tile it is on.
        var windowID: CGWindowID? {
            switch self {
            case .tile(let windowID), .button(_, let windowID): windowID
            case .outside, .panel: nil
            }
        }

        var command: DesktopWindow.Command? {
            if case .button(let command, _) = self { command } else { nil }
        }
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

extension PointerMap.Tile {
    /// The tile of `content` with its corner at `origin`.
    init(_ content: TileContent, _ layout: TileLayout, at origin: CGPoint) {
        self.init(
            windowID: content.windowID, frame: CGRect(origin: origin, size: layout.size),
            buttons: zip(content.buttons, layout.buttons).map { command, frame in
                PointerMap.Button(command: command, frame: frame.offsetBy(dx: origin.x, dy: origin.y))
            })
    }
}
