import Foundation

/// Where the Space number box goes: the middle of the usable part of the screen the pointer is on.
public enum SpaceNumberLayout {
    /// A screen as plain rects, in AppKit's screen coordinates: the origin is at the bottom left.
    public struct Screen: Equatable, Sendable {
        public let frame: CGRect
        /// The frame less the menu bar and the Dock.
        public let visibleFrame: CGRect

        public init(frame: CGRect, visibleFrame: CGRect) {
            self.frame = frame
            self.visibleFrame = visibleFrame
        }
    }

    public static let side: CGFloat = 140

    /// `fallback` is used when the pointer is on none of `screens`. Nil when there is no screen to put the box on.
    public static func frame(pointer: CGPoint, screens: [Screen], fallback: Screen?) -> CGRect? {
        // A pointer at the very top of a screen, where the menu bar puts it, reads as the frame's maxY. NSMouseInRect
        // counts that edge as inside. CGRect.contains does not. See docs/research/panels.md
        // "A pointer on the top edge of a screen is outside the screen's frame to CGRect.contains".
        guard let screen = screens.first(where: { NSMouseInRect(pointer, $0.frame, false) }) ?? fallback else { return nil }
        let visible = screen.visibleFrame
        return CGRect(x: visible.midX - side / 2, y: visible.midY - side / 2, width: side, height: side)
    }
}
