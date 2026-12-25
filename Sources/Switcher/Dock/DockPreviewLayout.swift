import Foundation

/// Where the per-app window panel goes. Frames are Cocoa screen coordinates (origin bottom-left).
enum DockPreviewAnchor: Equatable {
    /// Centered in a screen's visible frame, for a panel with no Dock icon to go beside.
    case centered(screen: CGRect)
    /// Next to a Dock icon, `gap` away from the Dock's edge, kept inside `screen`.
    case dockItem(item: CGRect, edge: DockEdge, gap: CGFloat, screen: CGRect)

    var screen: CGRect {
        switch self {
        case .centered(let screen), .dockItem(_, _, _, let screen): return screen
        }
    }
}

enum DockEdge: Equatable {
    case bottom
    case left
    case right
}

/// The panel's sizes and placement, as arithmetic, for one size setting. The setting changes the thumbnails alone: the
/// title row is the same at every size.
struct DockPreviewLayout {
    /// The room a window's thumbnail has.
    let thumbnailBox: CGSize

    init(size: SwitcherMetrics.Size) {
        thumbnailBox = switch size {
        case .small: CGSize(width: 200, height: 130)
        case .medium: CGSize(width: 280, height: 180)
        case .large: CGSize(width: 380, height: 245)
        }
    }

    /// A narrow window's tile hugs its thumbnail, but always fits the title row's buttons and app icon; the title
    /// truncates.
    static let minTileWidth = NativeLook.windowButtonsLeading(count: 3) + iconSize + iconTitleSpacing
    static let fontSize = CGFloat(12)
    /// The height of a tile's title row. It holds one line of `fontSize`.
    static let titleHeight = CGFloat(18)
    /// A text layer draws from its top, which leaves the capitals this much above the middle of the row.
    static let titleDrop = CGFloat(1)
    static let iconSize = CGFloat(16)
    static let iconTitleSpacing = CGFloat(6)
    static let rowSpacing = CGFloat(4)
    static let tileInset = CGFloat(6)
    /// A tile, top to bottom: one row with the window buttons, the app icon and the title, then the thumbnail — as in
    /// the switcher.
    var tileHeight: CGFloat { Self.thumbnailTop + thumbnailBox.height + Self.tileInset }
    private static let thumbnailTop = tileInset + titleHeight + rowSpacing
    static let gridPadding = CGFloat(8)
    /// Concentric corners: thumbnail, then the tile around it, then the panel around the tiles.
    static let tileCornerRadius = NativeLook.thumbnailCornerRadius + tileInset
    static let cornerRadius = tileCornerRadius + gridPadding
    /// Share of the screen width the grid may use before it wraps to a new row.
    static let maxWidthRatio = CGFloat(0.8)

    /// Fills the box's height and keeps the window's aspect ratio, unless that makes it wider than the box.
    /// An unknown or empty size (windowless apps, a window not read yet) gets the whole box.
    func thumbnailSize(windowSize: CGSize?) -> CGSize {
        Self.thumbnailSize(windowSize: windowSize, in: thumbnailBox)
    }

    private static func thumbnailSize(windowSize: CGSize?, in box: CGSize) -> CGSize {
        guard let windowSize, windowSize.width > 0, windowSize.height > 0 else { return box }
        let aspect = windowSize.width / windowSize.height
        let width = box.height * aspect
        if width <= box.width { return CGSize(width: width.rounded(), height: box.height) }
        return CGSize(width: box.width, height: (box.width / aspect).rounded())
    }

    /// The size a window's picture is drawn at. It has a shape of its own when a sheet hangs past the window. The tile
    /// keeps the width the window gives it: which windows fit is decided before their pictures are there.
    func pictureSize(_ capture: CGSize, windowSize: CGSize?) -> CGSize {
        let thumbnail = thumbnailSize(windowSize: windowSize)
        guard capture != windowSize else { return thumbnail }
        return Self.thumbnailSize(windowSize: capture, in: CGSize(width: thumbnail.width, height: thumbnailBox.height))
    }

    static func tileWidth(thumbnailWidth: CGFloat) -> CGFloat {
        max(thumbnailWidth, minTileWidth) + 2 * tileInset
    }

    /// One tile, top to bottom: a row with `buttons` window buttons, the app icon and the title, then the
    /// thumbnail. A window that offers no button starts with its icon at the edge. The app icon that stands in for a
    /// missing picture stays the size of an icon, as in the switcher, in the middle of the thumbnail's place.
    /// `pictureSize` is that of the picture, nil while there is none.
    func tile(thumbnailSize: CGSize, buttons count: Int, pictureSize: CGSize?) -> TileLayout {
        let width = Self.tileWidth(thumbnailWidth: thumbnailSize.width)
        let icon = CGRect(
            x: Self.tileInset + NativeLook.windowButtonsLeading(count: count),
            y: Self.tileInset + ((Self.titleHeight - Self.iconSize) / 2).rounded(),
            width: Self.iconSize, height: Self.iconSize)
        let titleX = icon.maxX + Self.iconTitleSpacing
        let title = CGRect(
            x: titleX, y: Self.tileInset + Self.titleDrop, width: max(0, width - titleX - Self.tileInset),
            height: Self.titleHeight - Self.titleDrop)
        let place = { (size: CGSize) in
            CGRect(origin: CGPoint(x: ((width - size.width) / 2).rounded(), y: Self.thumbnailTop), size: size)
        }
        let thumbnail = place(thumbnailSize)
        let standIn = min(thumbnailSize.width, thumbnailSize.height, (thumbnailBox.height * SwitcherMetrics.standInIconShare).rounded())
        let shown = pictureSize.map(place)
            ?? thumbnail.insetBy(dx: (thumbnail.width - standIn) / 2, dy: (thumbnail.height - standIn) / 2)
        return TileLayout(
            size: CGSize(width: width, height: tileHeight),
            buttons: NativeLook.windowButtonFrames(count: count, inset: Self.tileInset, rowHeight: Self.titleHeight),
            icon: icon, title: title, picture: shown)
    }

    /// The slot that says how many windows didn't fit.
    static let overflowTileWidth = tileWidth(thumbnailWidth: 0)

    /// The tiles the panel shows: the first `shownCount` windows, then, when `hiddenCount > 0`, the overflow
    /// label in the last origin of `layout`. `layout.maxX` is the panel's width.
    struct Grid: Equatable {
        var layout: TileGridLayout.Result
        var shownCount: Int
        var hiddenCount: Int
    }

    /// As many rows as fit in `heightMax`, and always at least one window. When rows are cut, the last slot of
    /// the last row kept becomes the overflow label. One re-layout is enough: no tile is narrower than the label,
    /// so putting it in a tile's slot never makes the grid taller. The exception is the at-least-one-window case:
    /// when one row fits and it holds a single tile, the label goes after that window, and when `widthMax` has no room
    /// for the two side by side it takes a second row, so the grid outgrows `heightMax`.
    func grid(widths: [CGFloat], widthMax: CGFloat, heightMax: CGFloat) -> Grid {
        let all = layout(widths, widthMax)
        let rows = maxRows(heightMax: heightMax)
        guard all.rows.count > rows else { return Grid(layout: all, shownCount: widths.count, hiddenCount: 0) }
        let shown = max(1, all.rows.prefix(rows).joined().count - 1)
        return Grid(layout: layout(Array(widths.prefix(shown)) + [Self.overflowTileWidth], widthMax),
            shownCount: shown, hiddenCount: widths.count - shown)
    }

    /// How many of these windows the panel has room for.
    func shownCount(windowSizes: [CGSize?], room: CGSize) -> Int {
        let widths = windowSizes.map { Self.tileWidth(thumbnailWidth: thumbnailSize(windowSize: $0).width) }
        return grid(widths: widths, widthMax: room.width, heightMax: room.height).shownCount
    }

    static func widthMax(anchor: DockPreviewAnchor) -> CGFloat {
        anchor.screen.width * maxWidthRatio
    }

    func maxRows(heightMax: CGFloat) -> Int {
        max(1, Int(((heightMax - Self.gridPadding) / (tileHeight + Self.gridPadding)).rounded(.down)))
    }

    /// The panel's room along the screen's height. Above a bottom Dock it starts `gap` above the icon, not at the
    /// visible frame's bottom: with an auto-hidden Dock the visible frame reaches almost to the screen's edge,
    /// under the icons.
    static func heightMax(anchor: DockPreviewAnchor) -> CGFloat {
        switch anchor {
        case .dockItem(let item, .bottom, let gap, let screen): return screen.maxY - max(screen.minY, item.maxY + gap)
        case .dockItem(_, _, _, let screen): return screen.height
        case .centered(let screen): return screen.height
        }
    }

    private func layout(_ widths: [CGFloat], _ widthMax: CGFloat) -> TileGridLayout.Result {
        TileGridLayout.compute(TileGridLayout.Input(widths: widths, tileHeight: tileHeight, widthMax: widthMax, padding: Self.gridPadding))
    }

    static func panelOrigin(panelSize: CGSize, anchor: DockPreviewAnchor) -> CGPoint {
        switch anchor {
        case .centered(let screen):
            return clamp(CGPoint(x: screen.midX - panelSize.width / 2, y: screen.midY - panelSize.height / 2), panelSize, screen)
        case .dockItem(let item, let edge, let gap, let screen):
            return clamp(dockItemOrigin(panelSize, item, edge, gap), panelSize, screen)
        }
    }

    private static func dockItemOrigin(_ size: CGSize, _ item: CGRect, _ edge: DockEdge, _ gap: CGFloat) -> CGPoint {
        switch edge {
        case .bottom: return CGPoint(x: item.midX - size.width / 2, y: item.maxY + gap)
        case .left: return CGPoint(x: item.maxX + gap, y: item.midY - size.height / 2)
        case .right: return CGPoint(x: item.minX - gap - size.width, y: item.midY - size.height / 2)
        }
    }

    /// Keeps the panel inside the screen; one larger than the screen sticks to its left and top edges. `grid` keeps the
    /// panel within its room except in the at-least-one-window case, where a panel above a bottom Dock can be moved
    /// down over the icon.
    private static func clamp(_ origin: CGPoint, _ size: CGSize, _ screen: CGRect) -> CGPoint {
        let x = max(screen.minX, min(origin.x, screen.maxX - size.width))
        let y = min(screen.maxY - size.height, max(origin.y, screen.minY))
        return CGPoint(x: x.rounded(), y: y.rounded())
    }
}
