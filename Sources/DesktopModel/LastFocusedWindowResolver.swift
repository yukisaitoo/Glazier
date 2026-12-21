import CoreGraphics

/// Which window an action aimed at "the window I am in" means. While one of this app's own panels has the
/// keyboard, the frontmost app is this app, so the answer comes from the order in which windows were focused.
enum LastFocusedWindowResolver {
    /// The window focused last among those the user can have in front of them now: not ours, not minimised, not
    /// of a hidden app, not a background tab, and on a Space that a display is showing. A window whose Spaces
    /// are not known yet counts as showing.
    static func window(among windows: [DesktopWindow], visibleSpaces: [UInt64], ownProcess: pid_t) -> DesktopWindow? {
        windows.filter { window in
            window.processID != ownProcess && !window.isMinimized && !window.isOfHiddenApp && !window.isInactiveTab
                && (window.spaceIDs.isEmpty || window.spaceIDs.contains(where: visibleSpaces.contains))
        }.min { $0.focusRank < $1.focusRank }
    }
}
