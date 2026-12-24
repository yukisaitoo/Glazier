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
    /// top left of the main display. The active screen is the one most of the window focused last is on. When the
    /// display whose menu bar is lit has no part of that window, the user has gone there since, to an empty Space or to
    /// a window of this app, and it is that one. Failing both it is the main display. Nil with no display.
    static func display(
        _ showOn: ShowOn, displays: [DesktopDisplay], focusedWindowFrame: CGRect?, pointer: CGPoint,
        displayWithActiveMenuBar: CGDirectDisplayID?
    ) -> DesktopDisplay? {
        switch showOn {
        case .screenWithMenuBar:
            return displays.first
        case .screenWithPointer:
            return displays.first { $0.frame.contains(pointer) } ?? displays.first
        case .activeScreen:
            let withTheWindow = displays.map { ($0, area(of: $0.frame.intersection(focusedWindowFrame ?? .null))) }.filter { $0.1 > 0 }
            let lit = displays.first { $0.id == displayWithActiveMenuBar }
            if let lit, !withTheWindow.contains(where: { $0.0 == lit }) { return lit }
            return withTheWindow.max { $0.1 < $1.1 }?.0 ?? displays.first
        }
    }

    private static func area(of rect: CGRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
