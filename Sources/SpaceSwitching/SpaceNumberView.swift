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
        wantsLayer = true
        layer?.cornerRadius = 18
        layer?.masksToBounds = true
        label.font = .systemFont(ofSize: 48, weight: .medium)
        label.alignment = .center
        label.translatesAutoresizingMaskIntoConstraints = false
        addSubview(label)
        let centered = [label.centerXAnchor.constraint(equalTo: centerXAnchor), label.centerYAnchor.constraint(equalTo: centerYAnchor)]
        NSLayoutConstraint.activate(centered)
    }

    @available(*, unavailable)
    public required init?(coder: NSCoder) { nil }
}
