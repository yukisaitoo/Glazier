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

    /// How many rows of tiles fit the panel at its tallest.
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
        widthOnDisplay = TilesPanelLayout.comfortableWidth(physicalWidth.map(Double.init))
        let shape = TilesPanelLayout.panelAspectRatio(
            screenWidth: displaySize.width, screenHeight: displaySize.height, widthOnScreen: widthOnDisplay)
        let (narrowest, widest) = TilesPanelLayout.goodValuesForThumbnailsWidthMinMax(shape, CGFloat(rows))
        tileWidthShares = narrowest...widest
    }

    /// The widest and the tallest the grid of tiles may be: the panel at its largest, less its padding.
    var maxGridWidth: CGFloat { (displaySize.width * widthOnDisplay - Self.panelPadding * 2).rounded() }
    var maxGridHeight: CGFloat { (displaySize.height * TilesPanelLayout.maxHeightOnScreen - Self.panelPadding * 2).rounded() }

    /// Every tile has this height: the rows share the grid's greatest height, after the spacing above the first
    /// row and below each row.
    var tileHeight: CGFloat { ((maxGridHeight - Self.tileSpacing) / CGFloat(rows) - Self.tileSpacing).rounded() }
    var minTileWidth: CGFloat { maxGridWidth * tileWidthShares.lowerBound - Self.tileSpacing * 2 }
    var maxTileWidth: CGFloat { maxGridWidth * tileWidthShares.upperBound - Self.tileSpacing * 2 }

    /// The row at the top of a tile, with the icon and the title.
    var titleRowHeight: CGFloat { max(iconSize, titleHeight) }

    /// The room a window's picture has in the widest tile.
    var pictureBox: CGSize {
        CGSize(
            width: maxTileWidth - Self.tileInset * 2,
            height: tileHeight - Self.tileInset * 2 - titleRowHeight - Self.titleToPictureSpacing)
    }
}
