import AppKit

/// What the snap preview draws: a rounded rectangle of the system's material with a thin edge, where the dragged
/// window will land.
final class SnapPreviewView: NSVisualEffectView {
    static let radius: CGFloat = 14

    private let edge = NSView()

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 400, height: 300))
        material = .hudWindow
        // The preview never belongs to the front app, and the default would draw it as the material of a window at the back.
        state = .active
        // The mask shapes the material itself. See docs/research/panels.md "A material in a clear window is shaped with a mask image".
        maskImage = Self.roundedMask
        edge.wantsLayer = true
        edge.layer?.cornerRadius = Self.radius
        edge.layer?.borderWidth = 1.5
        edge.layer?.borderColor = NSColor.white.withAlphaComponent(0.45).cgColor
        edge.frame = bounds
        edge.autoresizingMask = [.width, .height]
        addSubview(edge)
    }

    /// A rounded square that stretches to any size with its corners kept.
    private static let roundedMask: NSImage = {
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        return mask
    }()

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }
}
