import CoreGraphics
import DesktopModel

/// Which display the switcher's panel comes up on.
public enum SwitcherScreenResolver {
    public enum ShowOn: String, Codable, CaseIterable, Sendable {
        /// The display the user is working on.
        case activeScreen
        case screenWithPointer
        /// The main display: the one System Settings shows the menu bar on.
        case screenWithMenuBar
    }

    /// `displays` has the main display first. Everything is in the coordinates of a window's frame, origin at the
    /// top left of the main display. The active screen is the one most of the focused window is on. With no such
    /// window it is the one whose menu bar is the lit one, and failing that the main display. Nil with no display.
    public static func display(
        _ showOn: ShowOn, displays: [DesktopDisplay], focusedWindowFrame: CGRect?, pointer: CGPoint,
        displayWithActiveMenuBar: CGDirectDisplayID?
    ) -> DesktopDisplay? {
        switch showOn {
        case .screenWithMenuBar:
            return displays.first
        case .screenWithPointer:
            return displays.first { $0.frame.contains(pointer) } ?? displays.first
        case .activeScreen:
            let ofTheWindow = focusedWindowFrame.flatMap { frame in
                displays.map { ($0, area(of: $0.frame.intersection(frame))) }.filter { $0.1 > 0 }.max { $0.1 < $1.1 }?.0
            }
            return ofTheWindow ?? displays.first { $0.id == displayWithActiveMenuBar } ?? displays.first
        }
    }

    private static func area(of rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
