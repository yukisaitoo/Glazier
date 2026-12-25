import CoreGraphics

/// Every size the switcher's panel is built from, for one size setting on one display.
public struct SwitcherMetrics: Equatable, Sendable {
    public enum Size: String, Codable, CaseIterable, Sendable {
        case small
        case medium
        case large

        /// The side of the app icon in a tile's title row.
        var iconSize: CGFloat {
            switch self {
            case .small: 16
            case .medium: 20
            case .large: 22
            }
        }
        /// The title's font size. The font is the system's, at medium weight.
        var fontSize: CGFloat {
            switch self {
            case .small: 13
            case .medium: 14
            case .large: 16
            }
        }
        /// How many rows of tiles fit a display that is wider than high, and one that is higher than wide.
        func rows(isLandscape: Bool) -> Int {
            switch self {
            case .small: isLandscape ? 4 : 7
            case .medium: isLandscape ? 3 : 6
            case .large: isLandscape ? 2 : 5
            }
        }
    }

    /// Between the panel's edge and the tiles.
    static let panelPadding: CGFloat = 16
    static let panelCornerRadius: CGFloat = 32
    /// A tile's corners are concentric with the panel's: the outer radius less the padding between them.
    static let tileCornerRadius = panelCornerRadius - panelPadding
    /// Between a tile's edge and what it holds.
    static let tileInset: CGFloat = 10
    /// Between two tiles, and around the grid.
    static let tileSpacing: CGFloat = 1
    static let titleToPictureSpacing: CGFloat = 5
    static let iconToTitleSpacing: CGFloat = 6
    /// The share of the picture's box an app icon fills when it stands in for a picture.
    static let standInIconShare: CGFloat = 0.48

    /// How many rows share the panel at its tallest. More fit where `tileHeight` makes the tiles shorter than their share.
    let rows: Int
    let iconSize: CGFloat
    let fontSize: CGFloat
    /// The height of one line of the title, in the title font.
    let titleHeight: CGFloat
    let displaySize: CGSize
    /// The share of the display's width the panel may take.
    let widthOnDisplay: CGFloat
    /// The narrowest and the widest a tile may be, as shares of the grid's greatest width.
    let tileWidthShares: ClosedRange<CGFloat>

    /// `physicalWidth` is the display's width in millimetres, nil when the display does not say. `titleHeight`
    /// depends on the font alone and is measured by whoever has AppKit.
    init(size: Size, displaySize: CGSize, physicalWidth: CGFloat?, titleHeight: CGFloat) {
        rows = size.rows(isLandscape: displaySize.width >= displaySize.height)
        (iconSize, fontSize) = (size.iconSize, size.fontSize)
        self.titleHeight = titleHeight
        self.displaySize = displaySize
        widthOnDisplay = SwitcherPanelLayout.widthShare(physicalWidth.map(Double.init))
        let shape = SwitcherPanelLayout.panelAspectRatio(
            screenWidth: displaySize.width, screenHeight: displaySize.height, widthOnScreen: widthOnDisplay)
        let (narrowest, widest) = SwitcherPanelLayout.tileWidthShares(shape, CGFloat(rows))
        tileWidthShares = narrowest...widest
    }

    /// The widest the grid of tiles may be: the panel at its widest, less its padding.
    var maxGridWidth: CGFloat { (displaySize.width * widthOnDisplay - Self.panelPadding * 2).rounded() }
    /// The room for the grid in the panel at its tallest.
    private var gridRoom: CGFloat { (displaySize.height * SwitcherPanelLayout.maxHeightOnScreen - Self.panelPadding * 2).rounded() }
    /// The tallest the grid may be: as many whole rows as there is room for, so that a longer list is never cut off in the
    /// middle of a row. Never fewer than `rows`, whose rounded height can be a point more than their share.
    var maxGridHeight: CGFloat {
        let fitting = ((gridRoom - Self.tileSpacing) / (tileHeight + Self.tileSpacing)).rounded(.down)
        return min(gridRoom, max(CGFloat(rows), fitting) * (tileHeight + Self.tileSpacing) + Self.tileSpacing)
    }

    /// Every tile has this height: its share of the room, after the spacing above the first row and below each row, or
    /// less where the widest tile is too narrow for a picture of `widePictureShape` that tall. The rest would be empty.
    var tileHeight: CGFloat {
        let share = ((gridRoom - Self.tileSpacing) / CGFloat(rows) - Self.tileSpacing).rounded()
        return min(share, (pictureWidth / widePictureShape + heightAroundPicture).rounded())
    }
    /// The shape of a window that fills the display, width over height, and on a wider display that of a 16:10 window:
    /// few windows fill a very wide display.
    private var widePictureShape: CGFloat { min(displaySize.width / displaySize.height, 1.6) }
    var minTileWidth: CGFloat { maxGridWidth * tileWidthShares.lowerBound - Self.tileSpacing * 2 }
    var maxTileWidth: CGFloat { maxGridWidth * tileWidthShares.upperBound - Self.tileSpacing * 2 }

    /// The row at the top of a tile, with the icon and the title.
    var titleRowHeight: CGFloat { max(iconSize, titleHeight) }

    /// The room a window's picture has in the widest tile.
    var pictureBox: CGSize { CGSize(width: pictureWidth, height: tileHeight - heightAroundPicture) }
    private var pictureWidth: CGFloat { maxTileWidth - Self.tileInset * 2 }
    private var heightAroundPicture: CGFloat { Self.tileInset * 2 + titleRowHeight + Self.titleToPictureSpacing }
}
