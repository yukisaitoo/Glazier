import AppKit

/// One tile, drawn with layers alone: the app icon and the title in a row at the top, and under it the window's
/// picture or the app icon standing in for it. A tile is no view, so AppKit has nothing to walk, lay out or
/// redraw per window when the panel opens.
final class TileLayer: CALayer {
    private let icon = ImageLayer()
    private let title = CATextLayer()
    private let picture = ImageLayer()

    override init() {
        super.init()
        delegate = NoAnimationDelegate.shared
        title.delegate = NoAnimationDelegate.shared
        title.truncationMode = .end
        title.alignmentMode = .left
        [icon, title, picture].forEach(addSublayer)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    func show(_ content: TileContent, _ layout: TileLayout, at origin: CGPoint, _ style: TileStyle) {
        frame = CGRect(origin: origin, size: layout.size)
        icon.show(content.icon, in: layout.icon)
        title.string = content.title
        title.font = NSFont.systemFont(ofSize: style.metrics.fontSize, weight: .medium)
        title.fontSize = style.metrics.fontSize
        // Fixed colours, not the system's label colour: a dynamic colour resolves against the current appearance,
        // which is not always that of the panel.
        title.foregroundColor = style.isDark ? CGColor(gray: 1, alpha: 0.85) : CGColor(gray: 0, alpha: 0.8)
        title.contentsScale = style.scale
        title.frame = layout.title
        picture.contentsGravity = .resizeAspect
        picture.show(content.icon, in: layout.picture)
        picture.opacity = content.isDimmed ? NativeLook.dimmedOpacity : 1
    }

    /// Lets go of the images of a tile that is not in use: they are the largest thing a tile holds.
    func clear() {
        icon.contents = nil
        picture.contents = nil
        title.string = nil
    }
}
