import CoreGraphics
import DesktopModel

/// Which of an app's windows a Dock preview lists, and in what order.
enum AppWindowsListResolver {
    /// The app's windows, a tab group as the one tab it shows, the window focused last first, and minimised
    /// windows and those of a hidden app after the others. With `currentSpaceOnly`, a window on no Space that is
    /// showing is left out, unless it is minimised: macOS does not say reliably which Space a minimised window
    /// belongs to.
    static func list(
        of windows: [DesktopWindow], processID: pid_t, currentSpaceOnly: Bool, visibleSpaces: [UInt64]
    ) -> [DesktopWindow] {
        windows.filter { window in
            window.processID == processID && !window.isInactiveTab
                && (!currentSpaceOnly || window.isMinimized || window.spaceIDs.contains(where: visibleSpaces.contains))
        }.sorted(by: isBefore)
    }

    private static func isBefore(_ first: DesktopWindow, _ second: DesktopWindow) -> Bool {
        let (firstSinks, secondSinks) = (first.isMinimized || first.isOfHiddenApp, second.isMinimized || second.isOfHiddenApp)
        if firstSinks != secondSinks { return secondSinks }
        if first.focusRank != second.focusRank { return first.focusRank < second.focusRank }
        return first.creationOrder < second.creationOrder
    }
}
