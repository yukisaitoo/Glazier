import CoreGraphics

/// The sizes of the red badge a tile shows on its app icon, the Dock's unread count, worked out from the icon's
/// size.
struct DockBadgeLayout: Equatable, Sendable {
    /// A text longer than this shows as an empty badge.
    static let maxCharacters = 4

    /// The pill's height.
    let height: CGFloat
    /// The size of the font the text is drawn in.
    let textHeight: CGFloat
    /// Between the text and each end of the pill.
    let padding: CGFloat
    /// How far the badge hangs over the icon's top right corner.
    let overhang: CGFloat

    init(iconSize: CGFloat) {
        let wanted = max((iconSize * 0.43).rounded(), 11)
        textHeight = min(max((wanted * 0.57).rounded(), 8), 18)
        // Never taller than its text asks for.
        height = min(wanted, (textHeight / 0.57).rounded(.up))
        padding = max(2, (height * 0.10).rounded())
        overhang = (iconSize * 0.05).rounded()
    }

    /// What the badge shows for the Dock's text.
    static func shownText(_ text: String) -> String {
        text.count <= maxCharacters ? text : ""
    }

    /// The pill for a text that is `textWidth` wide: never narrower than a circle.
    func size(textWidth: CGFloat) -> CGSize {
        CGSize(width: max(height, textWidth + padding * 2).rounded(.up), height: height.rounded(.up))
    }

    /// Where the pill goes on a tile: over the top right corner of the icon, growing to the left.
    func frame(of size: CGSize, onIcon icon: CGRect) -> CGRect {
        CGRect(x: icon.maxX + overhang - size.width, y: icon.minY - overhang, width: size.width, height: size.height)
    }
}
