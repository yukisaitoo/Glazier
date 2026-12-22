import AppKit

/// The red badge as an image for a layer: a pill with the Dock's text in white.
@MainActor
enum DockBadgeImage {
    private struct Key: Hashable {
        let text: String
        let iconSize: CGFloat
        let scale: CGFloat
    }

    private static var images: [Key: CGImage] = [:]

    /// The badge for this text on an icon of this size, and its size in points. Nil when it cannot be drawn.
    static func image(_ text: String, iconSize: CGFloat, scale: CGFloat) -> CGImage? {
        let key = Key(text: DockBadgeLayout.shownText(text), iconSize: iconSize, scale: scale)
        if let image = images[key] { return image }
        let layout = DockBadgeLayout(iconSize: iconSize)
        let label = attributed(key.text, layout)
        let size = layout.size(textWidth: label.size().width)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB), let context = CGContext(
            data: nil, width: Int((size.width * scale).rounded()), height: Int((size.height * scale).rounded()),
            bitsPerComponent: 8, bytesPerRow: 0, space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { return nil }
        context.scaleBy(x: scale, y: scale)
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
        let pill = NSRect(origin: .zero, size: size)
        NSColor(srgbRed: 1, green: 0.25, blue: 0.2, alpha: 0.9).setFill()
        NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2).fill()
        let textSize = label.size()
        label.draw(at: NSPoint(x: pill.midX - textSize.width / 2, y: pill.midY - textSize.height / 2))
        NSGraphicsContext.restoreGraphicsState()
        let image = context.makeImage()
        images[key] = image
        return image
    }

    /// The size, in points, of the badge for this text.
    static func size(_ text: String, iconSize: CGFloat) -> CGSize {
        let layout = DockBadgeLayout(iconSize: iconSize)
        return layout.size(textWidth: attributed(DockBadgeLayout.shownText(text), layout).size().width)
    }

    private static func attributed(_ text: String, _ layout: DockBadgeLayout) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.font: NSFont.systemFont(ofSize: layout.textHeight), .foregroundColor: NSColor.white])
    }
}
