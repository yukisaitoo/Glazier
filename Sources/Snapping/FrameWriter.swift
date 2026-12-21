import CoreGraphics

/// Puts a window at a frame, through the separate position and size writes Accessibility has.
enum FrameWriter {
    /// Returns the frame the window ended with, which is the app's choice and may not be `target`, or nil when the
    /// app did not answer.
    static func write(_ target: CGRect, to window: some SnapWindow) -> CGRect? {
        // macOS limits a window's size to the display it is on, so the size is written before the move and again
        // after it. See docs/research/accessibility.md "Setting a frame takes size, then position, then size again".
        window.setSize(target.size)
        window.setPosition(target.origin)
        window.setSize(target.size)
        return window.frame()
    }
}
