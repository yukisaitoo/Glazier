import AppKit

/// What the Space number box draws: a number on a rounded square of the system's HUD material.
public final class SpaceNumberView: NSVisualEffectView {
    private let label = NSTextField(labelWithString: "")

    /// The text in the box. Empty for the moment between two switches made one after another.
    public var number: String {
        get { label.stringValue }
        set { label.stringValue = newValue }
    }

    public init() {
        super.init(frame: NSRect(x: 0, y: 0, width: SpaceNumberLayout.side, height: SpaceNumberLayout.side))
        material = .hudWindow
        // The box never belongs to the front app, and the default would draw it as the material of a window at the back.
        state = .active
        // The mask shapes the material itself. A corner radius on the layer is not used for that.
        // See docs/research/panels.md "A material in a clear window is shaped with a mask image".
        maskImage = Self.roundedMask(radius: 18)
        label.font = .systemFont(ofSize: 48, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        let centered = [label.centerXAnchor.constraint(equalTo: centerXAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor)]
        NSLayoutConstraint.activate(centered)
    }

    /// A rounded square that stretches to any size with its corners kept.
    private static func roundedMask(radius: CGFloat) -> NSImage {
        let side = radius * 2 + 1
        let mask = NSImage(size: NSSize(width: side, height: side), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
            return true
        }
        mask.capInsets = NSEdgeInsets(top: radius, left: radius, bottom: radius, right: radius)
        mask.resizingMode = .stretch
        return mask
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }
}
