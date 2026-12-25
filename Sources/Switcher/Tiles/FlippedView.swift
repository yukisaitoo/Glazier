import AppKit

/// A view whose y grows downward, as the tile layouts' does.
final class FlippedView: NSView {
    override var isFlipped: Bool { true }
}
