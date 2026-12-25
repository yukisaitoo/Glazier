import Cocoa

/// The look the switcher and the Dock previews share, so they read as one family.
enum NativeLook {
    static let cornerCurve = CALayerCornerCurve.continuous
    static let thumbnailCornerRadius = CGFloat(6)
    static let thumbnailShadowOpacity = Float(0.35)
    static let thumbnailShadowRadius = CGFloat(5)
    /// How far the shadow falls below the thumbnail.
    static let thumbnailShadowDrop = CGFloat(3)
    static let dimmedOpacity = Float(0.45)
    /// The window buttons, which `WindowButtonImage` draws: their diameter and the gap between them.
    static let windowButtonSize = CGFloat(14)
    static let windowButtonSpacing = CGFloat(7)
    /// Between the window buttons and the app icon after them.
    static let windowButtonsGap = CGFloat(8)

    /// How far `count` window buttons at the start of a tile's title row push along what follows them.
    static func windowButtonsLeading(count: Int) -> CGFloat {
        count > 0 ? CGFloat(count) * (windowButtonSize + windowButtonSpacing) - windowButtonSpacing + windowButtonsGap : 0
    }

    /// Where the buttons go in a title row `rowHeight` high that starts `inset` from the tile's left and top edges.
    static func windowButtonFrames(count: Int, inset: CGFloat, rowHeight: CGFloat) -> [CGRect] {
        let (side, step) = (windowButtonSize, windowButtonSize + windowButtonSpacing)
        let y = inset + ((rowHeight - side) / 2).rounded()
        return (0..<count).map { CGRect(x: inset + CGFloat($0) * step, y: y, width: side, height: side) }
    }

    /// The height of a layer that draws one line of a title. A line's default height is a point too little for some
    /// sizes of the system font, and a text layer cuts what hangs below it.
    static func titleHeight(of font: NSFont) -> CGFloat {
        (font.ascender - font.descender).rounded(.up)
    }

    /// Fixed sRGB values: a dynamic `NSColor`'s `cgColor` resolves against `NSAppearance.current`, not the
    /// view it is drawn in.
    static func selectionFill(isDark: Bool) -> CGColor {
        isDark ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.16) : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.09)
    }

    static func hoverFill(isDark: Bool) -> CGColor {
        isDark ? CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.08) : CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.045)
    }

    /// A soft drop shadow drawn by an empty layer of the thumbnail's size, placed behind it. `shadowPath` keeps
    /// CoreAnimation from rendering it offscreen from the image's alpha on every frame. The layer must be in its
    /// tree: the offset is in its own coordinates, which point down inside a flipped view's layer.
    static func applyThumbnailShadow(_ layer: CALayer, size: CGSize) {
        layer.shadowColor = CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 1)
        layer.shadowOpacity = thumbnailShadowOpacity
        layer.shadowRadius = thumbnailShadowRadius
        layer.shadowOffset = CGSize(width: 0, height: layer.contentsAreFlipped() ? thumbnailShadowDrop : -thumbnailShadowDrop)
        layer.shadowPath = CGPath(roundedRect: CGRect(origin: .zero, size: size),
            cornerWidth: thumbnailCornerRadius, cornerHeight: thumbnailCornerRadius, transform: nil)
    }

    /// Gives a panel's glass its rounded corners. It draws a straight outline outside its own rounded shape unless its
    /// layer is clipped to the same corners.
    /// See docs/research/panels.md "A glass view needs its layer clipped to its corners".
    @MainActor
    static func roundCorners(of glass: NSGlassEffectView, radius: CGFloat) {
        glass.cornerRadius = radius
        glass.wantsLayer = true
        glass.layer?.masksToBounds = true
        glass.layer?.cornerCurve = cornerCurve
        glass.layer?.cornerRadius = radius
    }

    static func roundThumbnail(_ layer: CALayer) {
        layer.cornerRadius = thumbnailCornerRadius
        layer.cornerCurve = cornerCurve
        layer.masksToBounds = true
    }
}
