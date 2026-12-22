import AppKit

/// Answers every question about a layer's actions with "none", so that a layer it is the delegate of never
/// animates a change. It holds no state, which is what makes it safe to share between threads.
final class NoAnimationDelegate: NSObject, CALayerDelegate, @unchecked Sendable {
    static let shared = NoAnimationDelegate()

    func action(for layer: CALayer, forKey event: String) -> (any CAAction)? { NSNull() }
}

/// Runs `body` with layer animations off. The switcher never animates: a tile that slid to its place would be a
/// tile the eye has to follow.
func withoutAnimation(_ body: () -> Void) {
    CATransaction.begin()
    defer { CATransaction.commit() }
    CATransaction.setDisableActions(true)
    body()
}

/// A view whose y grows downward, as the tile layouts' does.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}

/// A layer that shows one image and never animates.
final class ImageLayer: CALayer {
    override init() {
        super.init()
        contentsGravity = .resize
        magnificationFilter = .trilinear
        minificationFilter = .trilinear
        delegate = NoAnimationDelegate.shared
    }

    override init(layer: Any) {
        super.init(layer: layer)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { nil }

    /// `image` is an image or a surface. Nil clears the layer: tiles are reused, and the last window's picture
    /// must not stay.
    func show(_ image: Any?, in frame: CGRect) {
        contents = image
        if self.frame != frame { self.frame = frame }
    }
}
