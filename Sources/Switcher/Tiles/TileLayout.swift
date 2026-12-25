import CoreGraphics

/// Where everything in one tile goes: a row at the top like a window's title bar, with the app icon and the
/// title, and the window's picture under it. Coordinates are the tile's own, y growing downward.
struct TileLayout: Equatable, Sendable {
    /// What a tile shows under its title row.
    enum Picture: Equatable, Sendable {
        /// A captured picture of the window, of this size in points.
        case captured(CGSize)
        /// No picture yet, but one will come and the window's size is known. The app icon is drawn in a box of
        /// the window's shape, so that the tile does not change size when the picture replaces it.
        case awaited(windowSize: CGSize)
        /// The app icon stands in for good: there is no Screen Recording, or the window's size is not known.
        case icon

        /// `capture` is the size of the window's picture, nil while there is none.
        init(capture: CGSize?, windowSize: CGSize?, awaitsPictures: Bool) {
            if let capture {
                self = .captured(capture)
            } else if awaitsPictures, let windowSize, windowSize.width > 0, windowSize.height > 0 {
                self = .awaited(windowSize: windowSize)
            } else {
                self = .icon
            }
        }
    }

    let size: CGSize
    /// The window buttons, at the start of the title row as in a title bar, before the icon.
    let buttons: [CGRect]
    let icon: CGRect
    let title: CGRect
    /// The frame of the picture, or of the app icon that stands in for it.
    let picture: CGRect

    /// A tile laid out by other rules than the switcher's: the Dock preview's.
    init(size: CGSize, buttons: [CGRect], icon: CGRect, title: CGRect, picture: CGRect) {
        (self.size, self.buttons, self.icon, self.title, self.picture) = (size, buttons, icon, title, picture)
    }

    /// `buttons` is how many window buttons the tile shows. A window that offers fewer leaves no gap.
    init(_ picture: Picture, metrics: SwitcherMetrics, buttons count: Int = 0) {
        let inset = SwitcherMetrics.tileInset
        let pictureSize = Self.pictureSize(picture, metrics)
        let width = max(pictureSize.width + inset * 2, metrics.minTileWidth).rounded()
        size = CGSize(width: width, height: metrics.tileHeight)
        let rowHeight = metrics.titleRowHeight
        let iconY = inset + ((rowHeight - metrics.iconSize) / 2).rounded()
        buttons = NativeLook.windowButtonFrames(count: count, inset: inset, rowHeight: rowHeight)
        icon = CGRect(
            x: inset + NativeLook.windowButtonsLeading(count: count), y: iconY, width: metrics.iconSize, height: metrics.iconSize)
        let titleX = icon.maxX + SwitcherMetrics.iconToTitleSpacing
        title = CGRect(
            x: titleX, y: inset + ((rowHeight - metrics.titleHeight) / 2).rounded(), width: max(0, width - inset - titleX),
            height: metrics.titleHeight)
        let top = inset + rowHeight + SwitcherMetrics.titleToPictureSpacing
        let room = metrics.tileHeight - inset - top
        // A picture hangs from the title row. An icon standing in for one sits in the middle of the room.
        let pictureY = picture == .icon ? top + ((room - pictureSize.height) / 2).rounded() : top
        self.picture = CGRect(origin: CGPoint(x: ((width - pictureSize.width) / 2).rounded(), y: pictureY), size: pictureSize)
    }

    static func pictureSize(_ picture: Picture, _ metrics: SwitcherMetrics) -> CGSize {
        let box = metrics.pictureBox
        switch picture {
        case .captured(let size) where size.width > 0 && size.height > 0: return fitted(size, into: box)
        case .awaited(let size) where size.width > 0 && size.height > 0: return fitted(size, into: box)
        default:
            // An icon standing in for a window stays a picture the size of an icon, as in macOS's own Command Tab.
            let side = min(box.width, (box.height * SwitcherMetrics.standInIconShare).rounded())
            return CGSize(width: side, height: side)
        }
    }

    /// The size a picture is drawn at: its own size when it fits the box, since a small window is not blown up,
    /// and else the largest size of its shape that fits.
    static func fitted(_ image: CGSize, into box: CGSize) -> CGSize {
        if image.width < box.width && image.height < box.height { return image }
        let scale = min(box.width / image.width, box.height / image.height)
        return CGSize(width: (image.width * scale).rounded(), height: (image.height * scale).rounded())
    }
}
