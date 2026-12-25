import AppKit
import DesktopModel

/// One tile, drawn with layers alone: the app icon and the title in a row at the top, and under it the window's
/// picture or the app icon standing in for it. A tile is no view, so AppKit has nothing to walk, lay out or
/// redraw per window when the panel opens.
final class TileLayer: CALayer {
    private let buttons = DesktopWindow.Command.allCases.map { _ in ImageLayer() }
    /// What the tile shows now and how, kept for redrawing the window buttons.
    private var shown: (content: TileContent, look: TileLook)?
    private let icon = ImageLayer()
    private let title = CATextLayer()
    /// Behind the picture and of its size. The picture is clipped to its rounded corners, which would clip a
    /// shadow of its own.
    private let shadow = CALayer()
    private let picture = ImageLayer()
    private let badge = ImageLayer()
    /// A captured picture's surface belongs to this value, so it is held for as long as the layer shows it.
    private var capture: DesktopPicture?

    override init() {
        super.init()
        delegate = NoAnimationDelegate.shared
        title.delegate = NoAnimationDelegate.shared
        title.truncationMode = .end
        title.alignmentMode = .left
        shadow.delegate = NoAnimationDelegate.shared
        NativeLook.roundThumbnail(picture)
        (buttons + [icon, title, shadow, picture, badge]).forEach(addSublayer)
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    @MainActor
    func show(_ content: TileContent, _ layout: TileLayout, at origin: CGPoint, _ look: TileLook) {
        frame = CGRect(origin: origin, size: layout.size)
        shown = (content, look)
        for (index, button) in buttons.enumerated() {
            button.isHidden = index >= layout.buttons.count
            if index < layout.buttons.count { button.frame = layout.buttons[index] }
        }
        showButtons(isActive: false, hovered: nil)
        icon.show(content.icon, in: layout.icon)
        showBadge(content.badge, onIcon: layout.icon, look)
        title.string = content.title
        title.font = look.font
        title.fontSize = look.fontSize
        // Fixed colours, not the system's label colour: a dynamic colour resolves against the current appearance,
        // which is not always that of the panel.
        title.foregroundColor = look.isDark ? CGColor(gray: 1, alpha: 0.85) : CGColor(gray: 0, alpha: 0.8)
        title.contentsScale = look.scale
        title.frame = layout.title
        capture = content.capture
        // A captured picture fills its frame, which has its shape. The app icon standing in for one keeps its
        // own shape inside a frame that may have the window's.
        picture.contentsGravity = capture == nil ? .resizeAspect : .resize
        picture.show(capture?.layerContents ?? content.icon, in: layout.picture)
        picture.opacity = content.isDimmed ? NativeLook.dimmedOpacity : 1
        shadow.isHidden = capture == nil
        guard capture != nil else { return }
        shadow.frame = layout.picture
        shadow.opacity = picture.opacity
        NativeLook.applyThumbnailShadow(shadow, size: layout.picture.size)
    }

    /// The Dock's red badge, over the top right corner of the app icon.
    @MainActor
    private func showBadge(_ text: String?, onIcon icon: CGRect, _ look: TileLook) {
        badge.isHidden = text == nil
        guard let text else { return badge.contents = nil }
        let size = DockBadgeImage.size(text, iconSize: icon.width)
        badge.show(
            DockBadgeImage.image(text, iconSize: icon.width, scale: look.scale),
            in: DockBadgeLayout(iconSize: icon.width).frame(of: size, onIcon: icon))
    }

    /// Draws the window buttons in colour, for the selected tile and the one under the pointer, or grey, and the
    /// one the pointer is on with its symbol.
    @MainActor
    func showButtons(isActive: Bool, hovered: DesktopWindow.Command?) {
        guard let (content, look) = shown else { return }
        for (command, button) in zip(content.buttons, buttons) {
            button.contents = WindowButtonImage.image(WindowButtonImage.Look(
                command: command, isActive: isActive, isHovered: command == hovered, isFullscreen: content.isFullscreen,
                isDark: look.isDark, scale: look.scale))
        }
    }

    /// Lets go of the images of a tile that is not in use: they are the largest thing a tile holds.
    func clear() {
        shown = nil
        icon.contents = nil
        picture.contents = nil
        badge.contents = nil
        capture = nil
        shadow.isHidden = true
        title.string = nil
    }
}

extension [TileLayer] {
    /// Shows one tile per content. Layers are made once and reused: a missing one is added to `parent`, and one that is
    /// left over is hidden and emptied. `layouts` and `origins` may go on past the contents. Call it inside
    /// `withoutAnimation`.
    @MainActor
    mutating func show(
        _ contents: [TileContent], _ layouts: [TileLayout], at origins: [CGPoint], _ look: TileLook, in parent: CALayer?
    ) {
        while count < contents.count {
            let tile = TileLayer()
            append(tile)
            parent?.addSublayer(tile)
        }
        for (index, tile) in enumerated() {
            tile.isHidden = index >= contents.count
            guard index < contents.count else { tile.clear(); continue }
            tile.show(contents[index], layouts[index], at: origins[index], look)
        }
    }
}
